defmodule EvolvingMindsWeb.Layouts do
  @moduledoc "Document head and the frame around live pages."
  use EvolvingMindsWeb, :html

  embed_templates "layouts/*"

  @pages %{
    "/" =>
      {"Watch artificial life evolve",
       "A persistent artificial-life world you can watch live. Digital minds meet, cooperate, fight, have children and pass on their temper. Follow one, vote on the weather, or release your own."},
    "/tree" =>
      {"Dynasties and family trees",
       "The family trees of a living digital world. Search the latest 2,000 lives, see who descends from whom, and which families are still alive."},
    "/chronicle" =>
      {"Chronicle of the pond",
       "How an artificial-life world changes over hours and days: population by tribe, temper, energy and generations, plus extinctions, comebacks and records."},
    "/lab" =>
      {"Evolution lab",
       "Run your own artificial-life experiments in the browser. Choose a seed, temper and weather, repeat runs to compare outcomes, and share reproducible worlds. Works offline."},
    "/guide" =>
      {"How the simulation works",
       "The rules behind Evolving Minds: energy, aggression, curiosity, tribes and inheritance. Try an encounter with the real engine and use the public data."}
  }

  def metadata(conn) do
    base = EvolvingMindsWeb.Endpoint.url()
    path = if is_map_key(@pages, conn.request_path), do: conn.request_path, else: "/"
    {title, description} = @pages[path]

    %{
      title: title <> " | Evolving Minds",
      description: description,
      canonical: base <> path,
      image: base <> "/images/social-card.png",
      robots:
        if(String.starts_with?(conn.request_path, "/admin"),
          do: "noindex, nofollow",
          else: "index, follow"
        )
    }
  end

  attr :metadata, :map, required: true
  attr :icon, :string, required: true

  @doc "Search and sharing tags, common to live pages and the static lab."
  def head_metadata(assigns) do
    ~H"""
    <meta name="description" content={@metadata.description} />
    <meta name="theme-color" content="#8fd3c7" media="(prefers-color-scheme: light)" />
    <meta name="theme-color" content="#0f4a50" media="(prefers-color-scheme: dark)" />
    <link rel="canonical" href={@metadata.canonical} />
    <meta property="og:type" content="website" />
    <meta property="og:site_name" content="Evolving Minds" />
    <meta property="og:title" content={@metadata.title} />
    <meta property="og:description" content={@metadata.description} />
    <meta property="og:url" content={@metadata.canonical} />
    <meta property="og:image" content={@metadata.image} />
    <meta property="og:image:width" content="1200" />
    <meta property="og:image:height" content="630" />
    <meta
      property="og:image:alt"
      content="A pond full of small round and spiky creatures, orange and violet"
    />
    <meta name="twitter:card" content="summary_large_image" />
    <link rel="icon" type="image/svg+xml" href={@icon} />
    <link
      rel="alternate"
      type="application/atom+xml"
      title="Evolving Minds chronicle"
      href="/feed.xml"
    />
    <script type="application/ld+json">
      <%= Phoenix.HTML.raw(structured_data(@metadata)) %>
    </script>
    """
  end

  defp structured_data(metadata) do
    Jason.encode!(
      %{
        "@context" => "https://schema.org",
        "@type" => "WebApplication",
        "name" => "Evolving Minds",
        "url" => EvolvingMindsWeb.Endpoint.url() <> "/",
        "mainEntityOfPage" => metadata.canonical,
        "description" => metadata.description,
        "image" => metadata.image,
        "applicationCategory" => "EducationalApplication",
        "operatingSystem" => "Any",
        "browserRequirements" => "Requires JavaScript",
        "isAccessibleForFree" => true,
        "offers" => %{"@type" => "Offer", "price" => "0", "priceCurrency" => "EUR"}
      },
      escape: :html_safe
    )
  end
end
