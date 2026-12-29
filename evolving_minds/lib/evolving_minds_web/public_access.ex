defmodule EvolvingMindsWeb.PublicAccess do
  @moduledoc "Limits connected mounts, navigation and UI events before their handlers run."
  import Phoenix.LiveView
  alias EvolvingMindsWeb.RateLimiter

  def on_mount(:throttle, _params, session, socket) do
    key = session["visitor_key"]

    cond do
      not connected?(socket) ->
        {:cont, socket}

      is_binary(key) and RateLimiter.allow?({:public_mount, key}, 30, 60_000) ->
        {:cont,
         socket
         |> attach_hook(:public_events, :handle_event, fn _, _, socket -> budget(socket, key) end)
         |> attach_hook(:public_params, :handle_params, fn _, _, socket -> budget(socket, key) end)}

      true ->
        # Not "/": the page there would connect, be refused and reload forever.
        {:halt, redirect(socket, to: "/busy")}
    end
  end

  defp budget(socket, key) do
    if RateLimiter.allow?({:ui_events, key}, 80, 10_000),
      do: {:cont, socket},
      else: {:halt, put_flash(socket, :error, "Please slow down and try again shortly.")}
  end
end
