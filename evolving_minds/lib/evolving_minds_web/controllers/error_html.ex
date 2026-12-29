defmodule EvolvingMindsWeb.ErrorHTML do
  @moduledoc "Error pages. They stand alone: no session, no scripts, no database of minds."
  use EvolvingMindsWeb, :html

  @texts %{
    "404" => {"Nothing lives here", "This page does not exist, or it did not survive."},
    "429" =>
      {"Too many visits at once",
       "The pond limits how fast one visitor can connect. Wait a minute, then go back."},
    "500" =>
      {"Something broke on our side", "The world itself keeps running. Try again in a moment."}
  }

  def render(template, assigns) do
    status = template |> String.split(".") |> hd()

    {title, text} =
      Map.get(@texts, status, {Phoenix.Controller.status_message_from_template(template), ""})

    page(
      Map.merge(%{__changed__: nil}, Map.new(assigns))
      |> assign(title: title, text: text, status: status)
    )
  end

  defp page(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="robots" content="noindex" />
        <title>{@title} | Evolving Minds</title>
        <link rel="icon" type="image/svg+xml" href={~p"/images/favicon.svg"} />
        <link rel="stylesheet" href={~p"/assets/app.css"} />
      </head>
      <body>
        <main class="error-page">
          <svg viewBox="-1.3 -1.3 2.6 2.6" aria-hidden="true"><circle r="1" /><path d="M-.5-.3l.3.3m0-.3l-.3.3M.2-.3l.3.3m0-.3l-.3.3M-.3.45h.6" /></svg>
          <h1>{@title}</h1>
          <p>{@text}</p>
          <p><a class="button button-primary" href="/">Back to the pond</a></p>
          <p class="fine">Error {@status}</p>
        </main>
      </body>
    </html>
    """
  end
end
