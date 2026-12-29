defmodule EvolvingMindsWeb.BusyController do
  @moduledoc "Where throttled LiveView connections land: a page that opens no socket."
  use EvolvingMindsWeb, :controller

  def show(conn, _params) do
    conn
    |> put_status(429)
    |> put_resp_header("retry-after", "60")
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("x-robots-tag", "noindex")
    |> put_format(:html)
    |> put_view(html: EvolvingMindsWeb.ErrorHTML)
    |> put_layout(false)
    |> put_root_layout(false)
    |> render(:"429")
  end
end
