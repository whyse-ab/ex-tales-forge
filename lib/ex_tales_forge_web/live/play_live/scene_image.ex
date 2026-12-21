defmodule TalesForgeWeb.PlayLive.SceneImage do
  @moduledoc "The image of the place the player is in, for the Visuals panel."

  alias TalesForge.Visuals

  @doc "The served image URL of the session's current place, or `nil`."
  @spec current(map()) :: String.t() | nil
  defdelegate current(session), to: Visuals, as: :place_for_session
end
