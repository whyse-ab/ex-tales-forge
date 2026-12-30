defmodule TalesForge.Game.CharacterTalk.Slash do
  @moduledoc """
  Runs slash commands (`/` or `'`) from the 3D inn talk box through
  `TalesForge.Game.Chronicle.Talk.player/3`, handing `/say` and `/ask`
  into the character-voice turn (#1365).
  """

  alias TalesForge.Game.CharacterTalk
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Cast
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Story
  alias TalesForge.Game.Chronicle.Talk

  @spec run(%{game_id: Ecto.UUID.t(), slug: String.t(), words: String.t()}, keyword()) ::
          {:ok, CharacterTalk.turn() | %{chronicle: true, reply: String.t()}}
          | {:error, String.t()}
  def run(%{game_id: game_id, words: words}, opts \\ []) do
    case Cast.player(game_id) do
      player when is_binary(player) ->
        dispatch(
          %{game_id: game_id, words: words, opts: opts},
          Talk.player(game_id, player, words)
        )

      _missing ->
        {:error, "no player character in session"}
    end
  end

  defp dispatch(%{game_id: game_id, words: words, opts: opts}, %{
         outcome: {:said, _text},
         command: command
       }) do
    line = Command.turn_line(Chronicle.load(game_id), command, words)
    CharacterTalk.turn(%{id: game_id, caller: opts[:caller], opts: opts}, line)
  end

  defp dispatch(%{game_id: game_id, words: words, opts: opts}, %{
         outcome: {:ask, _command},
         command: command
       }) do
    line = Command.turn_line(Chronicle.load(game_id), command, words)
    ask = %{"person" => command.who, "hook" => command.about}

    CharacterTalk.turn(
      %{id: game_id, caller: opts[:caller], opts: Keyword.put(opts, :ask, ask)},
      line
    )
  end

  defp dispatch(_req, said), do: {:ok, %{chronicle: true, reply: reply(said)}}

  defp reply(said) do
    case blank_to_nil(said[:prose]) do
      nil -> Story.engine_line(said) || outcome_text(said[:outcome])
      prose -> prose
    end
  end

  defp outcome_text({_status, text}) when is_binary(text), do: text
  defp outcome_text(_outcome), do: ""

  defp blank_to_nil(text) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp blank_to_nil(_other), do: nil
end
