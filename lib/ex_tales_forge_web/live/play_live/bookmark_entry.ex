defmodule TalesForgeWeb.PlayLive.BookmarkEntry do
  @moduledoc false

  alias TalesForge.Game
  alias TalesForge.Game.Schemas.{SessionEvent, Turn}

  @spec build(Turn.t() | SessionEvent.t(), boolean()) :: map()
  def build(%Turn{} = turn, marked?), do: turn |> Game.gm_entry() |> Map.put(:marked, marked?)

  def build(%SessionEvent{} = event, marked?) do
    %{
      id: "chronicle-" <> event.id <> "-gm",
      role: "gm",
      text: event.payload["prose"] || "",
      marked: marked?
    }
  end
end
