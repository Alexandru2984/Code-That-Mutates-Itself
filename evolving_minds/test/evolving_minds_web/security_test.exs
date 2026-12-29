defmodule EvolvingMindsWeb.SecurityTest do
  use EvolvingMindsWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias EvolvingMindsWeb.{AdminAuth, ClientIdentity, RateLimiter}

  test "administrative mounts reject a public or forged session" do
    socket = %Phoenix.LiveView.Socket{endpoint: EvolvingMindsWeb.Endpoint}
    assert {:halt, denied} = AdminAuth.on_mount(:require_admin, %{}, %{}, socket)
    assert denied.redirected == {:redirect, %{to: "/", status: 302}}

    assert {:halt, _} =
             AdminAuth.on_mount(:require_admin, %{}, %{"admin_access" => "forged"}, socket)
  end

  test "public, admin and dashboard have distinct LiveView sessions" do
    sessions =
      EvolvingMindsWeb.Router.__routes__()
      |> Enum.filter(&(&1.path in ["/", "/admin/world", "/admin/dashboard/:page"]))
      |> Enum.map(&elem(&1.metadata.phoenix_live_view, 3).name)

    assert Enum.uniq(sessions) |> length() == 3
  end

  test "credential rotation revokes an already connected admin", %{conn: conn} do
    original = Application.fetch_env!(:evolving_minds, :admin_credentials)
    on_exit(fn -> Application.put_env(:evolving_minds, :admin_credentials, original) end)
    conn = put_req_header(conn, "authorization", "Basic " <> Base.encode64("admin:secret"))
    {:ok, view, _} = live(conn, "/admin/world")

    Application.put_env(:evolving_minds, :admin_credentials,
      username: "admin",
      password: "rotated"
    )

    render_click(view, "save_snapshot", %{})
    assert_redirect(view, "/")
  end

  test "malformed administrative commands are rejected without crashing", %{conn: conn} do
    conn = put_req_header(conn, "authorization", "Basic " <> Base.encode64("admin:secret"))
    {:ok, view, _} = live(conn, "/admin/world")

    for count <- ["0", "-1", "1000000000", "abc", [], 5] do
      assert render_click(view, "spawn", %{"count" => count}) =~ "Invalid command"
    end

    assert render_click(view, "set_epoch", %{"epoch" => "unknown-atom"}) =~ "Invalid epoch"
    assert Process.alive?(view.pid)
  end

  test "rate windows are atomic under concurrency and expire" do
    key = {:test, make_ref()}

    results =
      1..20 |> Task.async_stream(fn _ -> RateLimiter.allow?(key, 3, 50) end) |> Enum.to_list()

    assert Enum.count(results, &(&1 == {:ok, true})) == 3
    Process.sleep(60)
    assert RateLimiter.allow?(key, 3, 50)
  end

  test "untrusted peers cannot spoof budget identity with proxy headers", %{conn: conn} do
    original = ClientIdentity.key(conn)
    assert conn |> put_req_header("x-real-ip", "1.2.3.4") |> ClientIdentity.key() == original
  end

  test "public action budgets survive opening another LiveView", %{conn: conn} do
    before = MapSet.new(EvolvingMinds.World.get_all_entities())

    on_exit(fn ->
      for id <- EvolvingMinds.World.get_all_entities(), not MapSet.member?(before, id) do
        for {pid, _} <- Registry.lookup(EvolvingMinds.EntityRegistry, id),
            do: DynamicSupervisor.terminate_child(EvolvingMinds.EntitySupervisor, pid)
      end
    end)

    {:ok, first, _} = live(conn, "/")
    assert render_click(first, "spawn_mind", %{}) =~ "A new mind awakens"
    assert render_click(first, "spawn_mind", %{}) =~ "A new mind awakens"
    {:ok, second, _} = live(conn, "/")
    assert render_click(second, "spawn_mind", %{}) =~ "needs a moment"
  end

  describe "budget identity" do
    setup do
      Application.put_env(:evolving_minds, :trust_local_proxy, true)
      on_exit(fn -> Application.delete_env(:evolving_minds, :trust_local_proxy) end)
    end

    defp key_for(ip) do
      Phoenix.ConnTest.build_conn()
      |> put_req_header("x-real-ip", ip)
      |> ClientIdentity.key()
    end

    test "all addresses of one IPv6 /64 share a budget, other networks do not" do
      assert key_for("2001:db8:1:2::1") == key_for("2001:db8:1:2:ffff:ffff:ffff:ffff")
      refute key_for("2001:db8:1:2::1") == key_for("2001:db8:1:3::1")
      assert key_for("::ffff:198.51.100.7") == key_for("198.51.100.7")
      refute key_for("198.51.100.7") == key_for("198.51.100.8")
    end

    test "the key in the readable cookie cannot be reversed by hashing addresses" do
      ip = {198, 51, 100, 7}

      plain =
        :crypto.hash(:sha256, :erlang.term_to_binary(ip)) |> Base.url_encode64(padding: false)

      refute key_for("198.51.100.7") == plain
    end
  end

  test "a flood of identities cannot lock out new visitors or reset global budgets" do
    {:ok, limiter} =
      GenServer.start_link(RateLimiter,
        name: :"limiter-#{System.unique_integer([:positive])}",
        max_keys: 20
      )

    assert RateLimiter.allow?({:global, :spawn}, 1, 60_000, limiter)
    for i <- 1..500, do: assert(RateLimiter.allow?({:spawn, i}, 1, 60_000, limiter))

    assert RateLimiter.allow?({:spawn, :newcomer}, 1, 60_000, limiter)
    refute RateLimiter.allow?({:spawn, :newcomer}, 1, 60_000, limiter)
    refute RateLimiter.allow?({:global, :spawn}, 1, 60_000, limiter)
    assert map_size(:sys.get_state(limiter).windows) <= 20
  end

  test "throttled connections land on a page that opens no socket", %{conn: conn} do
    key = ClientIdentity.key(conn)
    for _ <- 1..30, do: RateLimiter.allow?({:public_mount, key}, 30, 60_000)

    assert {:error, {:redirect, %{to: "/busy"}}} = live(conn, "/")

    busy = get(conn, "/busy")
    assert get_resp_header(busy, "retry-after") == ["60"]
    refute response(busy, 429) =~ "data-phx-session"
  end

  test "navigation shares the interface budget", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")
    key = ClientIdentity.key(conn)
    for _ <- 1..80, do: RateLimiter.allow?({:ui_events, key}, 80, 10_000)
    assert render_patch(view, "/?mind=ABCDEF") =~ "Please slow down"
    refute has_element?(view, "#entity-detail")
  end

  test "documents forbid inline style blocks and foreign openers", %{conn: conn} do
    conn = get(conn, "/")
    [policy] = get_resp_header(conn, "content-security-policy")
    assert policy =~ "style-src 'self';"
    assert policy =~ "style-src-attr 'unsafe-inline'"
    refute policy =~ "script-src 'self' 'unsafe"
    assert get_resp_header(conn, "cross-origin-opener-policy") == ["same-origin"]
  end

  test "administrative changes leave an audit trail without addresses", %{conn: conn} do
    conn = put_req_header(conn, "authorization", "Basic " <> Base.encode64("admin:secret"))
    {:ok, view, _} = live(conn, "/admin/world")
    level = Logger.level()
    Logger.configure(level: :notice)
    on_exit(fn -> Logger.configure(level: level) end)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        render_click(view, "set_epoch", %{"epoch" => "normal"})
      end)

    assert log =~ "epoch normal"
    assert log =~ "Admin action by"
    refute log =~ conn.remote_ip |> :inet.ntoa() |> to_string()
  end
end
