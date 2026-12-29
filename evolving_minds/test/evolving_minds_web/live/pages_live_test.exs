defmodule EvolvingMindsWeb.PagesLiveTest do
  use EvolvingMindsWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias EvolvingMinds.Chronicle

  describe "chronicle" do
    setup do
      backup = Chronicle.export()
      on_exit(fn -> Chronicle.import(backup) end)
    end

    defp row(at, solari), do: [at, solari + 5, solari, 5, 80, 40, 60, 7]

    test "draws both ranges, breaks lines at gaps and offers a table", %{conn: conn} do
      now = div(System.system_time(:second), 60) * 60
      # Newest first: two stretches with an hour without measurements between them.
      minutes = for i <- Enum.concat(0..4, 65..69), do: row(now - i * 60, 10 + rem(i, 5))

      Chronicle.import(%{
        "minutes" => minutes,
        "quarters" => for(i <- 0..5, do: row(now - i * 900, 20)),
        "moments" => [
          [now, "legend", "Orla died after 9 kills", "PRUNED"],
          [now, "extinction", "The last of the Umbra died", nil]
        ]
      })

      {:ok, view, html} = live(conn, "/chronicle")
      assert html =~ "The last of the Umbra died."
      # Old records leave the ancestry book, and a link to nothing helps nobody.
      assert html =~ "Orla died after 9 kills."
      refute html =~ "See its record"

      lines =
        html |> Floki.parse_document!() |> Floki.find("#chart-tribes polyline.series-solari")

      assert length(lines) == 2
      assert has_element?(view, "#chart-tribes table td", "10")

      render_click(view, "range", %{"range" => "week"})
      assert_patch(view, "/chronicle?range=week")
      assert has_element?(view, "[aria-pressed=true]", "Last 7 days")
      assert render_click(view, "range", %{"range" => "decade"}) =~ "Last 7 days"
    end

    test "an empty history says so instead of drawing nothing", %{conn: conn} do
      Chronicle.import(%{})
      {:ok, _view, html} = live(conn, "/chronicle?range=nonsense")
      assert html =~ "Not enough measurements yet"
      assert html =~ "Nothing remarkable yet"
    end
  end

  describe "guide" do
    test "meetings use the engine's rules and thresholds", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/guide")

      meet = fn type, aggression ->
        view
        |> form("#meeting", meeting: %{type: type, aggression: aggression, curiosity: "80"})
        |> render_change()

        view |> element("#outcomes") |> render()
      end

      assert meet.("attack", "50") =~ "runs away"
      assert meet.("attack", "50") =~ "−6 energy, the visitor +8"
      assert meet.("attack", "51") =~ "−10 energy, the visitor −10"
      assert meet.("greet", "20") =~ "shares what it knows"
      assert meet.("greet", "20") =~ "greets back"
      assert meet.("greet", "90") =~ "+5 energy, the visitor −8"
    end

    test "hostile input falls back to safe values", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/guide")

      for params <- [%{"type" => "kill", "aggression" => "1e9", "curiosity" => %{}}, %{}] do
        assert render_hook(view, "meet", %{"meeting" => params}) =~ "Try a meeting"
      end

      assert render_hook(view, "meet", %{"meeting" => "text"}) =~ "Try a meeting"
    end
  end
end
