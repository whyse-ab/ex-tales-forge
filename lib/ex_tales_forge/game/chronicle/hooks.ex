defmodule TalesForge.Game.Chronicle.Hooks do
  @moduledoc """
  Hooks as chronicle facts (#899, decision 0032). Pure reads of the chronicle.

    * `%{"fact" => "hook", "id" => id, "text" => text, "names" => names}`: one
      per hook of the adventure, booked at the start.
    * `%{"fact" => "knows_hook", "npc" => id, "hook" => hook}`: the character
      knows the hook.
    * `%{"fact" => "hook.offered", "character" => id, "hook" => hook, "npc" => id}`:
      the NPC offered the hook to the player character. The engine books it
      when it accepts the NPC move `offer_lead <hook>`.

  A hook is named by its id or by one of its names.
  """

  alias TalesForge.Game.Chronicle.Facts

  @typedoc "A hook: its id, its text and its names."
  @type hook :: %{id: String.t(), text: String.t(), names: [String.t()]}

  @doc "The hooks of the chronicle, in chronicle order."
  @spec hooks([Facts.row()]) :: [hook()]
  def hooks(rows) do
    for h <- Facts.facts(rows, "hook") do
      %{id: h["id"], text: h["text"], names: List.wrap(h["names"])}
    end
    |> Enum.uniq_by(& &1.id)
  end

  @doc "The hook `id`, or nil."
  @spec hook([Facts.row()], String.t()) :: hook() | nil
  def hook(rows, id), do: Enum.find(hooks(rows), &(&1.id == id))

  @doc "The ids of the hooks `who` knows, in chronicle order."
  @spec known([Facts.row()], String.t()) :: [String.t()]
  def known(rows, who) do
    for %{"npc" => ^who, "hook" => hook} <- Facts.facts(rows, "knows_hook"), uniq: true, do: hook
  end

  @doc "The `hook.offered` facts of the chronicle, in chronicle order."
  @spec offered([Facts.row()]) :: [map()]
  def offered(rows), do: Facts.facts(rows, "hook.offered")

  @doc "True when `character` was offered the hook `hook`."
  @spec offered?([Facts.row()], String.t() | nil, String.t()) :: boolean()
  def offered?(rows, character, hook),
    do: Enum.any?(offered(rows), &(&1["character"] == character and &1["hook"] == hook))

  @doc "The hooks `character` was offered, in the order they were offered."
  @spec leads([Facts.row()], String.t()) :: [hook()]
  def leads(rows, character) do
    for %{"character" => ^character, "hook" => id} <- offered(rows),
        hook = hook(rows, id),
        hook != nil,
        uniq: true,
        do: hook
  end

  @doc """
  The hook that `word` names: its id, one of its names, or its id with the
  underscores as spaces. Only the hooks `among` (ids) resolve. Nil when none
  matches.
  """
  @spec resolve([Facts.row()], [String.t()], String.t()) :: hook() | nil
  def resolve(rows, among, word) do
    word = word |> String.trim() |> String.downcase()

    rows
    |> hooks()
    |> Enum.filter(&(&1.id in among))
    |> Enum.find(fn hook ->
      words = [hook.id, String.replace(hook.id, "_", " ") | hook.names]
      word in Enum.map(words, &String.downcase/1)
    end)
  end
end
