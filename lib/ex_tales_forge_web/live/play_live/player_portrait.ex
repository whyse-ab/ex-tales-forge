defmodule TalesForgeWeb.PlayLive.PlayerPortrait do
  @moduledoc "The portrait of the player character, for the Character tab of the play page (#1264)."

  alias TalesForge.Visuals

  @spec for_world(map()) :: String.t() | nil
  def for_world(world) do
    character = Map.get(world, "character") || %{}
    Visuals.portrait_for(character["portrait_url"], world["adventure_id"], character["id"])
  end
end
