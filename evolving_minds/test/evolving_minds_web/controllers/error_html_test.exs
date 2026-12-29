defmodule EvolvingMindsWeb.ErrorHTMLTest do
  use EvolvingMindsWeb.ConnCase, async: true

  import Phoenix.Template

  test "known errors explain themselves without scripts or a session" do
    for {status, title} <- [
          {"404", "Nothing lives here"},
          {"429", "Too many visits at once"},
          {"500", "Something broke on our side"}
        ] do
      html = render_to_string(EvolvingMindsWeb.ErrorHTML, status, "html", [])
      assert html =~ title
      assert html =~ ~s(href="/")
      refute html =~ "<script"
    end
  end

  test "other statuses fall back to their standard message" do
    assert render_to_string(EvolvingMindsWeb.ErrorHTML, "403", "html", []) =~ "Forbidden"
  end

  test "unknown pages answer 404 with the designed page", %{conn: conn} do
    assert conn |> get("/no-such-page") |> html_response(404) =~ "Nothing lives here"
  end
end
