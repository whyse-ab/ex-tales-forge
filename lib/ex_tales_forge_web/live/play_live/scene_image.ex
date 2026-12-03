defmodule TalesForgeWeb.PlayLive.SceneImage do
  @moduledoc "The image of the scene the player is in, for the Visuals panel."

  @doc "The image URL of the scene at the session's location, or nil. Needs `:scenes` preloaded."
  @spec current(map()) :: String.t() | nil
  def current(session) do
    location_id = Map.get(session.world_state || %{}, "location_id")

    session.scenes
    |> Enum.find(&(&1.location_id == location_id))
    |> case do
      %{image_url: url} when is_binary(url) and url != "" -> url
      _ -> nil
    end
  end
end
