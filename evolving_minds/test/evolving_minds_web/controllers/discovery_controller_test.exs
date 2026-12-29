defmodule EvolvingMindsWeb.DiscoveryControllerTest do
  use EvolvingMindsWeb.ConnCase, async: false

  test "robots points to the real sitemap and excludes operational paths", %{conn: conn} do
    body = conn |> get("/robots.txt") |> response(200)
    assert body =~ "Disallow: /admin/"
    assert body =~ "Disallow: /live/"
    assert body =~ "Sitemap: #{EvolvingMindsWeb.Endpoint.url()}/sitemap.xml"
  end

  test "sitemap lists only indexable canonical product pages", %{conn: conn} do
    body = conn |> get("/sitemap.xml") |> response(200)

    for path <- ~w(/ /tree /chronicle /lab /guide) do
      assert body =~ "#{EvolvingMindsWeb.Endpoint.url()}#{path}</loc>"
      assert conn |> get(path) |> html_response(200) =~ ~s(<h1)
    end

    refute body =~ "/admin"
    refute body =~ "?mind="
  end

  test "canonical and social metadata use the configured host, not request input", %{conn: conn} do
    conn = %{conn | host: "untrusted.example"}
    html = conn |> get("/tree") |> html_response(200)
    assert html =~ ~s(rel="canonical" href="#{EvolvingMindsWeb.Endpoint.url()}/tree")
    assert html =~ "Dynasties and family trees | Evolving Minds"
    assert html =~ "summary_large_image"
    refute html =~ "untrusted.example"
  end

  test "every public page has its own title, description and structured data", %{conn: conn} do
    heads =
      for path <- ~w(/ /tree /chronicle /lab /guide) do
        document = conn |> get(path) |> html_response(200) |> Floki.parse_document!()
        [json] = Floki.find(document, "script[type='application/ld+json']")

        assert %{"@type" => "WebApplication"} =
                 json |> Floki.children() |> to_string() |> Jason.decode!()

        [title] = Floki.attribute(document, "meta[property='og:title']", "content")
        [description] = Floki.attribute(document, "meta[name=description]", "content")
        assert String.length(description) in 80..220
        assert length(Floki.find(document, "h1")) == 1
        {title, description}
      end

    assert length(Enum.uniq_by(heads, &elem(&1, 0))) == 5
    assert length(Enum.uniq_by(heads, &elem(&1, 1))) == 5
  end

  test "the Atom feed carries escaped moments", %{conn: conn} do
    backup = EvolvingMinds.Chronicle.export()
    on_exit(fn -> EvolvingMinds.Chronicle.import(backup) end)

    EvolvingMinds.Chronicle.import(%{
      "minutes" => [],
      "quarters" => [],
      "moments" => [[1_800_000_000, "record", "<b>Vex & co</b> reached generation 30", "A&B"]]
    })

    conn = get(conn, "/feed.xml")
    body = response(conn, 200)
    assert ["application/atom+xml" <> _] = get_resp_header(conn, "content-type")
    assert body =~ "&lt;b&gt;Vex &amp; co&lt;/b&gt; reached generation 30"
    assert body =~ "2027-01-15T08:00:00Z"
    assert body =~ "/?mind=A%26B"
    refute body =~ "<b>"
  end

  test "admin metadata prohibits indexing", %{conn: conn} do
    conn =
      conn
      |> put_req_header("authorization", "Basic " <> Base.encode64("admin:secret"))
      |> get("/admin/world")

    assert html_response(conn, 200) =~ ~s(name="robots" content="noindex, nofollow")
    assert get_resp_header(conn, "x-robots-tag") == ["noindex, nofollow"]
  end
end
