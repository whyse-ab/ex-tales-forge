defmodule TalesForge.Game.Chronicle.Talk.Played do
  @moduledoc "Plays the command that the free-text read gives (#1312)."

  @spec played(Ecto.UUID.t() | nil, term(), {String.t(), String.t()}) :: map()

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Talk.Narration
  alias TalesForge.Game.Chronicle.Talk.Question
  alias TalesForge.Game.Prose

  def played(_session_id, nil, _who),
    do: %{session_id: nil, actor: nil, command: nil, outcome: :speech, facts: []}

  def played(session_id, {:ok, command}, _who), do: resolve(session_id, command)

  def played(_session_id, {:clarify, reason}, {actor, input}) do
    command = %Command{verb: Command.verb(reason.verb), actor: actor, input: input}
    %{session_id: nil, actor: nil, command: command, outcome: {:clarify, reason}, facts: []}
  end

  defp resolve(session_id, command) do
    {outcome, facts} = Chronicle.run(session_id, {:resolve, command})

    %{
      session_id: session_id,
      actor: command.actor,
      command: command,
      outcome: outcome,
      facts: facts
    }
  end

  @spec narrate(map(), module(), String.t()) :: map()
  def narrate(%{outcome: {kind, _}} = said, adapter, _narrator)
      when kind in [:ask, :said, :clarify],
      do: Question.finish(said, adapter)

  def narrate(%{command: command} = said, _adapter, _narrator)
      when is_nil(command) or command.verb in [:skills, :leads],
      do: said |> Map.merge(%{narration: nil, prose: nil}) |> Map.drop([:session_id, :actor])

  def narrate(%{session_id: session_id, actor: actor} = said, adapter, narrator) do
    rows = Chronicle.load(session_id)

    narration = %{
      actor: Facts.name(rows, actor),
      outcome: said.outcome,
      facts: said.facts,
      perceives: Narration.perceives(said.command, rows, actor),
      seller: Narration.seller(said, rows, actor),
      clues: Narration.clues(said.facts, rows, actor),
      place: Narration.refusal_place(said, rows, actor)
    }

    prose =
      spoken(adapter.speak(narrator, Narration.text(narration), session_id: session_id))

    said |> Map.merge(%{narration: narration, prose: prose}) |> Map.drop([:session_id, :actor])
  end

  defp spoken({:ok, prose}), do: Prose.plain(prose)
  defp spoken({:error, _reason}), do: nil
end
