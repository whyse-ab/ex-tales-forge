defmodule TalesForge.Game.Records.Persist.Mind do
  @moduledoc """
  Persists the character mind step inside the turn's `Ecto.Multi` transaction
  (#1231, decision 0116).
  """

  alias TalesForge.Characters.Mind
  alias TalesForge.Game.Rules.Mechanics

  @doc "Adds the idempotent Mind persistence step to the turn's `Ecto.Multi`."
  @spec apply_multi(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def apply_multi(multi, %{world: world, ctx: ctx}) do
    Ecto.Multi.run(multi, :character_mind, fn _repo, %{session: saved} ->
      apply_saved(saved, world, Map.get(ctx, :mind_step))
    end)
  end

  defp apply_saved(saved, world, %{npc: npc, deltas: deltas}) do
    if saved.status == "dead" or Mechanics.dead?(world) do
      {:ok, :skipped}
    else
      {:ok, Mind.apply_deltas(saved.id, npc, deltas)}
    end
  end

  defp apply_saved(_saved, _world, _none), do: {:ok, :none}
end
