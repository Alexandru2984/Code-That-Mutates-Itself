defmodule EvolvingMindsWeb.Router do
  use EvolvingMindsWeb, :router

  import Phoenix.LiveDashboard.Router

  @secure_browser_headers %{
    # Inline style attributes position data (bars, meters); inline <style>
    # blocks stay forbidden.
    "content-security-policy" =>
      "default-src 'self'; " <>
        "base-uri 'self'; " <>
        "connect-src 'self'; " <>
        "font-src 'self' data:; " <>
        "form-action 'self'; " <>
        "frame-ancestors 'none'; " <>
        "img-src 'self' data:; " <>
        "object-src 'none'; " <>
        "script-src 'self'; " <>
        "style-src 'self'; style-src-attr 'unsafe-inline'",
    "cross-origin-opener-policy" => "same-origin",
    "permissions-policy" => "camera=(), microphone=(), geolocation=()",
    "x-frame-options" => "DENY"
  }

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug EvolvingMindsWeb.ClientIdentity
    plug :fetch_live_flash
    plug :put_root_layout, html: {EvolvingMindsWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers, @secure_browser_headers
    plug EvolvingMindsWeb.CSPNonce
  end

  pipeline :static_documents do
    plug :put_secure_browser_headers, @secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", EvolvingMindsWeb do
    pipe_through :browser

    live_session :public, on_mount: [{EvolvingMindsWeb.PublicAccess, :throttle}] do
      live "/", WorldLive
      live "/tree", TreeLive
      live "/chronicle", ChronicleLive
      live "/guide", GuideLive
    end
  end

  scope "/", EvolvingMindsWeb do
    pipe_through :api

    get "/healthz", HealthController, :show
    get "/api/world", WorldController, :export
    get "/api/minds/:id", WorldController, :mind
    get "/api/chronicle", WorldController, :chronicle
  end

  scope "/", EvolvingMindsWeb do
    get "/robots.txt", DiscoveryController, :robots
    get "/sitemap.xml", DiscoveryController, :sitemap
    get "/feed.xml", DiscoveryController, :feed
  end

  scope "/", EvolvingMindsWeb do
    pipe_through :static_documents
    get "/busy", BusyController, :show
    get "/lab", OfflineController, :show
    get "/offline", OfflineController, :show
    get "/service-worker", OfflineController, :worker
    get "/service-worker.js", OfflineController, :worker
    get "/manifest.webmanifest", OfflineController, :manifest
  end

  pipeline :admin do
    plug EvolvingMindsWeb.AdminAuth
  end

  scope "/admin" do
    pipe_through [:browser, :admin]

    live_session :admin, on_mount: [{EvolvingMindsWeb.AdminAuth, :require_admin}] do
      live "/world", EvolvingMindsWeb.AdminLive
    end

    live_dashboard "/dashboard",
      metrics: EvolvingMindsWeb.Telemetry,
      csp_nonce_assign_key: :csp_nonce,
      on_mount: [{EvolvingMindsWeb.AdminAuth, :require_admin}]
  end
end
