defmodule EvolvingMindsWeb.ErrorJSON do
  @moduledoc "JSON body for errors: the status message."

  def render(template, _assigns),
    do: %{errors: %{detail: Phoenix.Controller.status_message_from_template(template)}}
end
