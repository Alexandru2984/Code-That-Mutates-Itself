defmodule EvolvingMindsWeb.Genealogy do
  @moduledoc """
  One shared, periodically rebuilt index of the ancestry book.

  Sorting and grouping two thousand records per visitor, and keeping three
  copies of them in every open page, made `/tree` the cheapest way to
  exhaust the server. The index is built here once and pages only ever
  receive the rows they display.
  """
  use GenServer

  alias EvolvingMinds.{Ancestry, StateStore}
  alias EvolvingMindsWeb.{Dynasties, Observatory}

  @max_age_ms 5_000
  @page_size 40
  @defaults %{query: "", life: "all", tribe: "all", view: "recent", family_id: nil, page: 1}

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  def defaults, do: @defaults

  @doc "Normalizes untrusted filter parameters."
  def filters(params) when is_map(params) do
    %{
      query: Observatory.text(params["query"], 100),
      life: Observatory.allowed(params["life"], ~w(all alive dead), "all"),
      tribe: Observatory.allowed(params["tribe"], ~w(all solari umbra), "all")
    }
  end

  @doc "Returns one page of the book. `fresh: true` ignores the cached index."
  def page(filters, opts \\ []) do
    GenServer.call(__MODULE__, {:page, Map.merge(@defaults, filters), opts[:fresh] == true})
  end

  @doc "Median lifetime in seconds of the recorded minds that died, or `nil`."
  def median_life, do: GenServer.call(__MODULE__, :median_life)

  @impl true
  def init(_), do: {:ok, nil}

  @impl true
  def handle_call({:page, filters, fresh}, _from, index) do
    index = if fresh, do: build(), else: current(index)
    {:reply, project(index, filters), index}
  end

  def handle_call(:median_life, _from, index) do
    index = current(index)
    {:reply, index.median_life, index}
  end

  defp current(nil), do: build()
  defp current(index), do: if(now() - index.built_at > @max_age_ms, do: build(), else: index)

  defp build do
    living = Map.new(StateStore.get_all_states(), &{&1.id, Map.take(&1, [:traits, :energy])})

    records =
      Enum.map(Ancestry.all(), fn record ->
        record
        |> Map.put(:alive, is_map_key(living, record.id))
        |> Map.merge(Map.get(living, record.id, %{}))
      end)

    names = Map.new(records, &{&1.id, &1.name})
    records = Enum.map(records, &Map.put(&1, :parent_name, names[&1.parent_id]))

    %{
      built_at: now(),
      refreshed_at: DateTime.utc_now(),
      recent: records |> Enum.sort_by(& &1.born_at, :desc) |> Enum.map(&{&1, 0}),
      forest: forest(records),
      families: Dynasties.summarize(records),
      total: length(records),
      alive: Enum.count(records, & &1.alive),
      median_life:
        median(for(%{died_at: at} = r when is_integer(at) <- records, do: at - r.born_at))
    }
  end

  defp median([]), do: nil
  defp median(ages), do: ages |> Enum.sort() |> Enum.at(div(length(ages), 2)) |> max(0)

  defp project(index, filters) do
    query = String.downcase(filters.query)
    family = Enum.find(index.families, &(&1.id == filters.family_id))

    rows =
      Enum.filter(if(filters.view == "family", do: index.forest, else: index.recent), fn {r, _} ->
        (is_nil(family) or MapSet.member?(family.member_ids, r.id)) and
          (String.contains?(String.downcase(r.name || ""), query) or
             String.contains?(String.downcase(r.id), query)) and
          (filters.tribe == "all" or to_string(r.tribe) == filters.tribe) and
          (filters.life == "all" or filters.life == "alive" == r.alive)
      end)

    pages = max(ceil(length(rows) / @page_size), 1)
    page = filters.page |> max(1) |> min(pages)

    %{
      filters: %{filters | page: page, family_id: family && family.id},
      family: family && Map.delete(family, :member_ids),
      families: index.families |> Enum.take(3) |> Enum.map(&Map.delete(&1, :member_ids)),
      family_count: length(index.families),
      rows: Enum.slice(rows, (page - 1) * @page_size, @page_size),
      matches: length(rows),
      pages: pages,
      total: index.total,
      alive: index.alive,
      refreshed_at: index.refreshed_at
    }
  end

  # A visited set and depth bound tolerate legacy/cyclic ancestry; pagination
  # caps rendered rows, and indentation is capped separately for small screens.
  defp forest(records) do
    children = Enum.group_by(records, & &1.parent_id)
    ids = MapSet.new(records, & &1.id)

    roots =
      records
      |> Enum.filter(&(is_nil(&1.parent_id) or not MapSet.member?(ids, &1.parent_id)))
      |> Enum.sort_by(& &1.born_at, :desc)

    Enum.map(roots ++ records, &{&1, 0}) |> walk(children, MapSet.new(), []) |> Enum.reverse()
  end

  defp walk([], _children, _seen, rows), do: rows

  defp walk([{record, depth} | rest], children, seen, rows) do
    if MapSet.member?(seen, record.id) or depth > 64 do
      walk(rest, children, seen, rows)
    else
      next =
        children
        |> Map.get(record.id, [])
        |> Enum.sort_by(& &1.born_at)
        |> Enum.map(&{&1, depth + 1})

      walk(next ++ rest, children, MapSet.put(seen, record.id), [{record, depth} | rows])
    end
  end

  defp now, do: System.monotonic_time(:millisecond)
end
