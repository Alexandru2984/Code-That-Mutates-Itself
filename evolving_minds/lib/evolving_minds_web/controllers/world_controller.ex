defmodule EvolvingMindsWeb.WorldController do
  @moduledoc "Read-only public data. Open to other origins: nothing here depends on who asks."
  use EvolvingMindsWeb, :controller

  alias EvolvingMinds.{Ancestry, Chronicle, StateStore}
  alias EvolvingMindsWeb.{ClientIdentity, Observatory, RateLimiter, WorldPublisher}

  @public_fields ~w(id name tribe traits energy generation parent_id born_at kills)a

  plug :open_to_other_origins
  plug :throttle

  def export(conn, _params) do
    snapshot = WorldPublisher.current_snapshot()
    entities = Enum.map(snapshot.entities, &Map.take(&1, @public_fields))

    conn
    |> put_resp_header("content-disposition", ~s(attachment; filename="evolving-minds.json"))
    |> json(%{
      version: 1,
      exported_at: DateTime.utc_now(),
      epoch: snapshot.epoch,
      summary: Observatory.summary(entities),
      entities: entities,
      statistics: snapshot.stats,
      records: snapshot.all_time
    })
  end

  def mind(conn, %{"id" => id}) do
    state = if Observatory.id?(id), do: StateStore.get_state(id)
    record = if Observatory.id?(id), do: Ancestry.get(id)

    if state || record do
      ancestors =
        for ancestor <- id |> Ancestry.lineage() |> Enum.drop(1),
            do: Map.take(ancestor, [:id, :name, :generation])

      (record || %{})
      |> Map.merge(Map.take(state || %{}, @public_fields))
      |> Map.merge(%{alive: state != nil, ancestors: ancestors})
      |> then(&json(conn, &1))
    else
      conn |> put_status(404) |> json(%{error: "No such mind in the ancestry book"})
    end
  end

  def chronicle(conn, _params) do
    json(conn, %{
      version: 1,
      minutes: Chronicle.series(:hours),
      quarters: Chronicle.series(:week),
      moments: Chronicle.moments()
    })
  end

  defp open_to_other_origins(conn, _) do
    conn
    |> put_resp_header("access-control-allow-origin", "*")
    |> put_resp_header("cross-origin-resource-policy", "cross-origin")
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("x-content-type-options", "nosniff")
  end

  defp throttle(conn, _) do
    if RateLimiter.allow?({:export, ClientIdentity.key(conn)}, 30, 60_000) do
      conn
    else
      conn
      |> put_status(429)
      |> put_resp_header("retry-after", "60")
      |> json(%{error: "Rate limit reached"})
      |> halt()
    end
  end
end
