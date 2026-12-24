defmodule TalesForge.Game.Records.Persist.Mind do
  @moduledoc """
  Persists the character mind step inside the turn's `Ecto.Multi` transaction
  (#1231, #1238, decision 0116), and books a one-line player dossier memory on
  sharp trust shifts.
  """

  alias TalesForge.Game.Records.Persist.MindObservation

  @doc "Adds the idempotent Mind persistence step to the turn's `Ecto.Multi`."
  @spec apply_multi(Ecto.Multi.t(), map()) :: Ecto.Multi.t()
  def apply_multi(multi, store) do
    Ecto.Multi.run(multi, :character_mind, fn repo, %{session: game} ->
      MindObservation.apply_step(repo, game, store)
    end)
  end
end
