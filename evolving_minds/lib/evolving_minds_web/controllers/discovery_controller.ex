defmodule EvolvingMindsWeb.DiscoveryController do
  @moduledoc "What crawlers and feed readers ask for."
  use EvolvingMindsWeb, :controller

  alias EvolvingMinds.Chronicle

  @entries 40

  def robots(conn, _) do
    conn
    |> cached("text/plain", 3600)
    |> send_resp(200, """
    User-agent: *
    Allow: /
    Disallow: /admin/
    Disallow: /api/
    Disallow: /live/
    Disallow: /healthz
    Disallow: /busy
    Sitemap: #{EvolvingMindsWeb.Endpoint.url()}/sitemap.xml
    """)
  end

  def sitemap(conn, _) do
    locations =
      for path <- ~w(/ /tree /chronicle /lab /guide),
          do: ["<url><loc>", escape(EvolvingMindsWeb.Endpoint.url() <> path), "</loc></url>"]

    conn
    |> cached("application/xml", 3600)
    |> send_resp(200, [
      ~s(<?xml version="1.0" encoding="UTF-8"?>),
      ~s(<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">),
      locations,
      "</urlset>"
    ])
  end

  def feed(conn, _) do
    base = EvolvingMindsWeb.Endpoint.url()
    host = URI.parse(base).host
    moments = Chronicle.moments(@entries)
    updated = if moments == [], do: 0, else: hd(moments).at

    entries =
      for moment <- moments do
        digest = :erlang.phash2({moment.at, moment.kind, moment.text})
        link = if moment.mind, do: "/?" <> URI.encode_query(mind: moment.mind), else: "/chronicle"

        [
          "<entry><id>tag:#{host},2026:#{moment.at}-#{digest}</id>",
          "<title>",
          escape(moment.text),
          "</title><updated>",
          iso(moment.at),
          ~s(</updated><link href="),
          escape(base <> link),
          ~s("/><summary>),
          escape(moment.text),
          ".</summary></entry>"
        ]
      end

    conn
    |> cached("application/atom+xml", 300)
    |> send_resp(200, [
      ~s(<?xml version="1.0" encoding="UTF-8"?><feed xmlns="http://www.w3.org/2005/Atom">),
      "<title>Evolving Minds chronicle</title>",
      "<subtitle>Big moments in a small artificial world</subtitle>",
      ["<id>", escape(base <> "/chronicle"), "</id><updated>", iso(updated), "</updated>"],
      ~s(<author><name>Evolving Minds</name></author>),
      [~s(<link rel="self" href="), escape(base <> "/feed.xml"), ~s("/>)],
      [~s(<link href="), escape(base <> "/chronicle"), ~s("/>)],
      entries,
      "</feed>"
    ])
  end

  defp cached(conn, type, seconds) do
    conn
    |> put_resp_content_type(type)
    |> put_resp_header("cache-control", "public, max-age=#{seconds}")
    |> put_resp_header("x-content-type-options", "nosniff")
  end

  defp iso(unix), do: unix |> DateTime.from_unix!() |> DateTime.to_iso8601()
  defp escape(text), do: text |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
end
