defmodule TalesForge.Webkit.ScriptedGm do
  @moduledoc """
  The creation GM of the WebKit check (`test/webkit/README.md`): no model and
  no network. Each reply waits `WEBKIT_GM_DELAY_MS` (default 1500), so the
  browser can act while the GM thinks. The first reply asks a long question,
  the second fills the core from the player's line, and every later reply only
  talks.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  @question "Here begins your tale. Tell me your name, and where you come from, " <>
              "and what you carried away from the life you had before the road found you?"

  @impl true
  def propose(request) do
    Process.sleep(String.to_integer(System.get_env("WEBKIT_GM_DELAY_MS", "1500")))

    case Enum.count(request.turns, &match?({:player, _}, &1)) do
      1 ->
        {:ok, %{"say" => @question}}

      2 ->
        {:ok,
         %{
           "say" => "Then it is written, Kit Vale.",
           "name" => "Kit Vale",
           "people" => "human",
           "class" => "thief",
           "origin" => "miner",
           "paragraph" => "Kit Vale left the seams with quick hands and a quiet name."
         }}

      n ->
        {:ok, %{"say" => "Noted, line #{n}."}}
    end
  end
end
