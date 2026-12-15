defmodule TalesForge.World.Canon.Decision do
  @moduledoc """
  Ecto schema: a founder decision on one difference of one session
  (`canon_decisions`). One row for each session and difference key. A new
  decision on the same key replaces the old one.

  Actions: `session_only` (keep as session-only), `add_to_canon` (record
  the approved change, with `seed_patch` for a pull request) and `error`
  (mark as error). No action changes the session.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @actions ~w(session_only add_to_canon error)

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "canon_decisions" do
    field :diff_key, :string
    field :action, :string
    field :founder, :string
    field :difference, :map, default: %{}
    field :seed_patch, :string

    belongs_to :game_session, TalesForge.Game.Schemas.GameSession

    timestamps(type: :utc_datetime_usec)
  end

  @doc "The decision actions."
  @spec actions() :: [String.t()]
  def actions, do: @actions

  @doc false
  def changeset(decision, attrs) do
    decision
    |> cast(attrs, [:game_session_id, :diff_key, :action, :founder, :difference, :seed_patch])
    |> validate_required([:game_session_id, :diff_key, :action, :founder])
    |> validate_inclusion(:action, @actions)
    |> validate_format(:founder, ~r/^[^@\s]+@[^@\s]+$/, message: "must be a founder email")
  end
end

defmodule TalesForge.World.Canon.SeedPatch do
  @moduledoc """
  The proposed seed change for one "Add to canon" decision, as text for a
  pull request. It names the pack file and the change, and it copies only
  the session data of the difference. The app never writes seed files: a
  person opens the pull request.
  """

  alias TalesForge.World.Canon.Difference

  @doc "Returns the proposed patch for the difference in the adventure."
  @spec propose(Difference.t(), String.t() | nil) :: String.t()
  def propose(%Difference{} = d, adventure_id) do
    dir = "priv/adventures/#{adventure_id || "<adventure>"}"
    {file, change} = change(d, dir)

    """
    File: #{file}
    Change (#{d.kind}, #{d.entity_id}):
    #{change}
    """
  end

  defp change(%Difference{kind: :new_place} = d, dir) do
    {"#{dir}/world/#{d.entity_id}.md",
     "Add the place #{d.entity_id}. Name: #{d.session["name"]}. Exits: #{exits(d.session)}."}
  end

  defp change(%Difference{kind: :changed_place} = d, dir) do
    {"#{dir}/world/#{d.entity_id}.md",
     "Set name #{inspect(d.seed["name"])} → #{inspect(d.session["name"])}. " <>
       "Set exits #{exits(d.seed)} → #{exits(d.session)}."}
  end

  defp change(%Difference{kind: :new_entity} = d, dir) do
    {"#{dir}/npcs/#{d.entity_id}.json",
     "Add the NPC #{d.entity_id}. Name: #{d.session["name"]}. Fill in the NPC fields from the session."}
  end

  defp change(%Difference{} = d, dir) do
    fact = %{"kind" => d.session["kind"] || "fact", "text" => d.session["text"]}

    {"#{dir}/world/#{d.entity_id}.md (a place) or #{dir}/npcs/#{d.entity_id}.json (an NPC)",
     "Add the fact to entity #{inspect(d.entity_id)}:\n" <> Jason.encode!(fact, pretty: true)}
  end

  defp exits(%{"exits" => exits}) when is_list(exits), do: "[" <> Enum.join(exits, ", ") <> "]"
  defp exits(_), do: "[]"
end

defmodule TalesForge.World.Canon.Decision.Ruling do
  @moduledoc """
  A founder decision on one difference (`TalesForge.World.Canon.decide/1`): the
  game `session`, the `difference`, the `action` (`"session_only"`,
  `"add_to_canon"` or `"error"`) and the `founder` who decided.
  """

  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.World.Canon.{Decision, Difference, SeedPatch}

  @enforce_keys [:session, :difference]
  defstruct [:session, :difference, action: nil, founder: nil]

  @type t :: %__MODULE__{
          session: GameSession.t(),
          difference: Difference.t(),
          action: String.t() | nil,
          founder: String.t() | nil
        }

  @doc """
  The `TalesForge.World.Canon.Decision` changeset of the ruling. An `"add_to_canon"`
  ruling carries the proposed seed patch.
  """
  @spec decision(t()) :: Ecto.Changeset.t()
  def decision(%__MODULE__{session: %GameSession{} = session, difference: %Difference{} = d} = r) do
    patch =
      if r.action == "add_to_canon",
        do: SeedPatch.propose(d, get_in(session.world_state || %{}, ["adventure_id"]))

    Decision.changeset(%Decision{}, %{
      game_session_id: session.id,
      diff_key: d.key,
      action: r.action,
      founder: r.founder,
      difference: Difference.to_map(d),
      seed_patch: patch
    })
  end
end
