defmodule TalesForge.Game.Records.Persist.Mind do
  @moduledoc """
  Persists the character mind step inside the turn's `Ecto.Multi` transaction
  (#1231, decision 0116).
  """

  alias TalesForge.Characters
  alias TalesForge.Game.Rules.Mechanics

  @doc "Adds the idempotent Mind persistence step to the turn's `Ecto.Multi`."
  @spec apply_multi(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def apply_multi(multi, %{world: world, ctx: ctx}) do
    Ecto.Multi.run(multi, :character_mind, fn _repo, %{session: game} ->
      apply_saved(game, world, Map.get(ctx, :mind_step))
    end)
  end

  defp apply_saved(game, world, %{character_id: character_id, deltas: deltas}) do
    if game.status == "dead" or Mechanics.dead?(world) do
      {:ok, :skipped}
    else
      {:ok, Characters.apply_mind_deltas(game.id, character_id, deltas)}
    end
  end

  defp apply_saved(_game, _world, _none), do: {:ok, :none}
end
