defmodule TalesForgeWeb.GameDebugController do
  @moduledoc """
  The bots' read-only view of played games (`TalesForge.GameDebug`).

  - `GET /internal/debug/sessions?character=<text>&limit=<n>`: games whose
    player character name contains the text (400 without it).
  - `GET /internal/debug/sessions/:id?limit=<n>`: one game's newest turns, the
    intent result of each, the open offer, NPC memory, and the characters'
    coins and inventory now (404 for an unknown id).

  The secret `TALES_FORGE_DEBUG_TOKEN` is the bearer token (config
  `:debug_api`), compared in constant time (`TalesForgeWeb.PeerToken`). Token
  unset: 404 (the routes are off). Missing or wrong token: 401. No route
  writes, calls an LLM or records an AI call.
  """

  use TalesForgeWeb, :controller

  alias TalesForge.GameDebug
  alias TalesForgeWeb.PeerToken

  @doc "Finds games by character name."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, params) do
    guarded(conn, fn conn ->
      case String.trim(to_string(params["character"])) do
        "" -> conn |> put_status(400) |> json(%{"error" => "character is required"})
        text -> json(conn, GameDebug.find(text, params["limit"]))
      end
    end)
  end

  @doc "One game."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"id" => id} = params) do
    guarded(conn, fn conn ->
      case GameDebug.show(id, params["limit"]) do
        {:ok, body} -> json(conn, body)
        :error -> conn |> put_status(404) |> json(%{"error" => "not found"})
      end
    end)
  end

  defp guarded(conn, respond) do
    case GameDebug.token() do
      nil ->
        PeerToken.not_found(conn)

      expected ->
        if PeerToken.authorized?(conn, expected) do
          respond.(put_resp_header(conn, "cache-control", "no-store"))
        else
          PeerToken.unauthorized(conn)
        end
    end
  end
end
