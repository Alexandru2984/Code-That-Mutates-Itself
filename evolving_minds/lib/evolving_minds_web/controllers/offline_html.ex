defmodule EvolvingMindsWeb.OfflineHTML do
  @moduledoc "The lab as a standalone document. It must stay identical for every visitor to be cacheable."
  use EvolvingMindsWeb, :html

  def page(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html
      lang="en"
      data-worker-url={"/service-worker?v=" <> EvolvingMindsWeb.OfflineAssets.cache_id()}
    >
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
        <meta name="robots" content={if @offline, do: "noindex, follow", else: "index, follow"} />
        <title>
          {if @offline, do: "Offline evolution lab | Evolving Minds", else: @metadata.title}
        </title>
        <EvolvingMindsWeb.Layouts.head_metadata metadata={@metadata} icon={@icon} />
        <link rel="manifest" href="/manifest.webmanifest" />
        <link rel="stylesheet" href={@css} />
        <script defer src={@js}>
        </script>
      </head>
      <body>
        <a href="#main-content" class="skip-link">Skip to content</a>
        <EvolvingMindsWeb.LabPage.page offline={@offline} />
      </body>
    </html>
    """
  end
end
