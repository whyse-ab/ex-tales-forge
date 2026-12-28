defmodule TalesForge.Webkit.ScriptedGm do
  @moduledoc """
  The creation GM of the WebKit check (`test/webkit/README.md`): no model and
  no network. Each reply waits `WEBKIT_GM_DELAY_MS` (default 1500), so the
  browser can act while the GM thinks. The first reply asks a long question,
  the second fills the name and the story (the player's line sets the people,
  class and origin, never the GM), and every later reply only
  talks, except that a line with "strong" in it leans STR strong (so a tweak
  that maxed STR is parked, slice 6).
  """
  @behaviour TalesForge.Characters.Creation.Conversation.Adapter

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
           "appearance" => "A patched grey coat and quick, ink-stained hands.",
           "paragraph" => "Kit Vale left the seams with quick hands and a quiet name."
         }}

      n ->
        {:player, last} = Enum.find(Enum.reverse(request.turns), &match?({:player, _}, &1))
        lean = if last =~ "strong", do: %{"str" => "strong"}, else: %{}
        {:ok, Map.put(lean, "say", "Noted, line #{n}.")}
    end
  end
end
