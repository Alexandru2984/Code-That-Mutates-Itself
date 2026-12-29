defmodule EvolvingMindsWeb.GenealogyTest do
  use ExUnit.Case, async: false

  alias EvolvingMinds.Ancestry
  alias EvolvingMindsWeb.Genealogy

  setup do
    prefix = "GEN#{System.unique_integer([:positive])}"

    records =
      for i <- 1..95 do
        %{
          id: "#{prefix}-#{i}",
          name: "#{prefix}name",
          tribe: if(rem(i, 2) == 0, do: :solari, else: :umbra),
          parent_id: if(i > 1, do: "#{prefix}-1"),
          generation: if(i > 1, do: 2, else: 1),
          born_at: i,
          died_at: i + 1,
          cause: :killed,
          killer_id: nil
        }
      end

    Ancestry.import(records)
    Genealogy.page(%{}, fresh: true)
    %{prefix: prefix}
  end

  test "pages are bounded and out-of-range pages are clamped", %{prefix: prefix} do
    book = Genealogy.page(%{query: prefix, page: 99})
    assert %{matches: 95, pages: 3, filters: %{page: 3}} = book
    assert length(book.rows) == 15
    assert length(Genealogy.page(%{query: prefix, page: -4}).rows) == 40
  end

  test "family focus, tribe and life filters combine", %{prefix: prefix} do
    book = Genealogy.page(%{family_id: prefix <> "-1", tribe: "solari", view: "family"})
    assert book.matches == 47
    assert book.family.total == 95

    assert Enum.all?(book.rows, fn {r, depth} ->
             depth == 1 and r.parent_name == prefix <> "name"
           end)

    assert Genealogy.page(%{family_id: prefix <> "-1", life: "alive"}).matches == 0
    assert Genealogy.page(%{family_id: "unknown"}).family == nil
  end

  test "untrusted filters fall back to safe defaults" do
    assert Genealogy.filters(%{"query" => %{}, "life" => "undead", "tribe" => ["x"]}) ==
             %{query: "", life: "all", tribe: "all"}
  end

  test "pages never carry the full book" do
    size = Genealogy.page(%{}) |> :erlang.external_size()
    assert size < 40_000
  end
end
