defmodule EvolvingMindsWeb.ClientIdentity do
  @moduledoc """
  Derives an opaque budget key, trusting X-Real-IP only from a configured loopback proxy.

  An IPv6 visitor normally controls a whole /64, so the network is the
  identity there: counting single addresses would hand out fresh budgets
  for free. The key is an HMAC because it travels in a readable cookie, and
  a plain hash of an IPv4 address can be reversed by trying all of them.
  """
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts), do: put_session(conn, :visitor_key, key(conn))

  def key(conn) do
    network = conn |> address() |> network() |> :erlang.term_to_binary()

    secret = EvolvingMindsWeb.Endpoint.config(:secret_key_base)

    :crypto.mac(:hmac, :sha256, secret, ["visitor", network])
    |> Base.url_encode64(padding: false)
  end

  defp address(conn) do
    with true <- Application.get_env(:evolving_minds, :trust_local_proxy, false),
         true <- conn.remote_ip in [{127, 0, 0, 1}, {0, 0, 0, 0, 0, 0, 0, 1}],
         [value] when byte_size(value) <= 45 <- get_req_header(conn, "x-real-ip"),
         {:ok, ip} <- value |> String.to_charlist() |> :inet.parse_address() do
      ip
    else
      _ -> conn.remote_ip
    end
  end

  defp network({0, 0, 0, 0, 0, 0xFFFF, high, low}),
    do: {div(high, 256), rem(high, 256), div(low, 256), rem(low, 256)}

  defp network({a, b, c, d, _, _, _, _}), do: {a, b, c, d}
  defp network(ipv4), do: ipv4
end
