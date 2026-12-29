defmodule EvolvingMindsWeb.WorldControllerTest do
  use EvolvingMindsWeb.ConnCase, async: false

  alias EvolvingMinds.{Ancestry, World}

  test "one mind is readable while alive and after its death", %{conn: conn} do
    {:ok, pid} = World.spawn_entity(name: "Apione", tribe: :umbra)
    id = World.id_of(pid)
    wait(fn -> Ancestry.get(id) end)

    body = conn |> get("/api/minds/#{id}") |> json_response(200)
    assert %{"alive" => true, "name" => "Apione", "tribe" => "umbra", "energy" => 100} = body
    assert body["ancestors"] == []
    refute Map.has_key?(body, "behavior_fn")

    World.terminate_entity(id)
    wait(fn -> Ancestry.get(id).died_at end)
    wait(fn -> is_nil(EvolvingMinds.StateStore.get_state(id)) end)

    assert %{"alive" => false, "cause" => "terminated"} =
             conn |> get("/api/minds/#{id}") |> json_response(200)
  end

  test "unknown and malformed ids answer 404", %{conn: conn} do
    for id <- ["nobody", String.duplicate("x", 500), "%FF%FE"] do
      assert conn |> get("/api/minds/#{id}") |> response(404) |> is_binary()
    end
  rescue
    # Plug rejects invalid UTF-8 before the controller sees it.
    error in Phoenix.ActionClauseError -> reraise error, __STACKTRACE__
    error in Plug.Conn.InvalidQueryError -> assert error.plug_status == 400
  end

  test "public data is readable from other origins without credentials", %{conn: conn} do
    for path <- ["/api/world", "/api/chronicle", "/api/minds/nobody"] do
      conn = get(conn, path)
      assert get_resp_header(conn, "access-control-allow-origin") == ["*"]
      assert get_resp_header(conn, "access-control-allow-credentials") == []
      assert get_resp_header(conn, "set-cookie") == []
    end
  end

  test "the chronicle exposes both resolutions and its moments", %{conn: conn} do
    assert %{"minutes" => minutes, "quarters" => _, "moments" => moments} =
             conn |> get("/api/chronicle") |> json_response(200)

    assert is_list(minutes) and is_list(moments)
  end

  test "all endpoints share one budget per visitor", %{conn: conn} do
    for _ <- 1..15, do: assert(conn |> get("/api/world") |> response(200))
    for _ <- 1..15, do: assert(conn |> get("/api/chronicle") |> response(200))
    limited = get(conn, "/api/minds/nobody")
    assert json_response(limited, 429)
    assert get_resp_header(limited, "retry-after") == ["60"]
  end

  defp wait(fun, attempts \\ 50) do
    cond do
      value = fun.() -> value
      attempts == 0 -> flunk("condition not met in time")
      true -> Process.sleep(20) && wait(fun, attempts - 1)
    end
  end
end
