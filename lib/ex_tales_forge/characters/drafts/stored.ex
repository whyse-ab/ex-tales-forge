defmodule TalesForge.Characters.Drafts.Term do
  @moduledoc """
  A draft as it is stored (`character_drafts.draft`): an Erlang term.

  It is written with `encode/1` and read with `open/2`, which upgrades a draft
  saved before a field was added (the missing field gets its default) or with
  an old class id (`Parts.OldClass`), and
  refuses a draft of another adventure.
  """

  alias TalesForge.Characters.Creation.{Adjustments, Draft}
  alias TalesForge.Characters.Creation.Parts.{OldClass, OldSlip, Stored}

  @doc "The stored form of `draft`."
  @spec encode(Draft.t()) :: binary()
  def encode(%Draft{} = draft), do: :erlang.term_to_binary(draft)

  @doc """
  The draft stored in `bin`, upgraded, when it belongs to `adventure_id` (a
  pre-slice-6 list of tweaks becomes the net ones). Only
  terms that use existing atoms decode; a bad term gives `:error`.
  """
  @spec open(binary(), String.t()) :: {:ok, Draft.t()} | :error
  def open(bin, adventure_id) do
    # A draft stored before slice 5 names the old slip struct; this makes
    # that atom exist, so `:safe` can decode the draft.
    OldSlip.name()

    case :erlang.binary_to_term(bin, [:safe]) do
      %Draft{adventure_id: ^adventure_id} = draft -> {:ok, upgrade(draft)}
      _ -> :error
    end
  rescue
    ArgumentError -> :error
  end

  defp upgrade(%Draft{} = draft) do
    defaults = Map.from_struct(%Draft{adventure_id: draft.adventure_id, seed_key: draft.seed_key})
    draft = struct(Draft, Map.merge(defaults, Map.from_struct(draft)))
    OldClass.upgrade(Stored.upgrade(%{draft | adjustments: Adjustments.new(draft.adjustments)}))
  end
end

defmodule TalesForge.Characters.Creation.Parts.Stored do
  @moduledoc """
  A stored draft brought up to this version's parts
  (`TalesForge.Characters.Drafts.Term`, no migration):

  * a draft saved before parts existed gets its GM agreement (the
    conversation's old `agreed` key, which is dropped) as GM parts, its
    people, class and origin and paragraph included;
  * a part saved as a plain map (#729) becomes a `Parts.Part`;
  * a draft saved with the old slip gets its text as GM parts
    (`Parts.OldSlip`);
  * a `"pronouns"` part becomes the sex part (`TalesForge.Characters.Creation.Sex.upgrade/1`).
  """

  alias TalesForge.Characters.Creation.{Parts, Sex}
  alias TalesForge.Characters.Creation.Parts.{OldCore, OldSlip, Part}

  @doc "`draft` with its parts as this version keeps them."
  @spec upgrade(map()) :: map()
  def upgrade(%{parts: parts, conversation: %{} = talk} = draft) do
    {agreed, talk} = Map.pop(talk, :agreed)
    parts = Map.new(parts, fn {key, part} -> {key, Part.from(part)} end)

    %{draft | parts: from_agreed(parts, agreed), conversation: talk}
    |> OldSlip.upgrade()
    |> Sex.upgrade()
  end

  def upgrade(draft), do: draft

  defp from_agreed(parts, %{} = agreed) when parts == %{},
    do: Parts.put_all(%{}, OldCore.writes(agreed) ++ Parts.writes(agreed), :gm)

  defp from_agreed(parts, _agreed), do: parts
end

defmodule TalesForge.Characters.Creation.Parts.OldClass do
  @moduledoc """
  A draft stored with an old class id (`"wizard"`, `"cleric"`, `"druid"`)
  brought up to the new one (`TalesForge.GameCharacter.Class.upgrade/1`, no
  migration), in the draft's class and in its class part. Who set the part
  does not change.
  """

  alias TalesForge.GameCharacter.Class

  @doc "`draft` with its class and class part renamed."
  @spec upgrade(map()) :: map()
  def upgrade(%{class: class, parts: %{"class" => %{value: value} = part} = parts} = draft),
    do: %{
      draft
      | class: Class.upgrade(class),
        parts: %{parts | "class" => %{part | value: Class.upgrade(value)}}
    }

  def upgrade(%{class: class} = draft), do: %{draft | class: Class.upgrade(class)}
end

defmodule TalesForge.Characters.Creation.Parts.OldCore do
  @moduledoc """
  The people, class and origin of a GM agreement stored before parts existed
  (`TalesForge.Characters.Creation.Parts.Stored`). The GM no longer sends them,
  so a `Proposal` has no such fields, but an old stored one still holds them.
  """

  @core [{"people", :people_id}, {"class", :class_id}, {"origin", :origin_id}]

  @doc "The core writes the old `agreed` map holds (a nil value writes nothing)."
  @spec writes(map()) :: [{String.t(), String.t() | nil, nil}]
  def writes(agreed), do: for({key, field} <- @core, do: {key, Map.get(agreed, field), nil})
end

defmodule TalesForge.Characters.Creation.Parts.OldSlip do
  @moduledoc """
  A draft stored with the old slip (before slice 5, the conversation's `slip`
  key) brought up to the page's parts (`Parts.Stored.upgrade/1`, no
  migration). The slip's appearance becomes the Look part, its personality
  the Carry part and its line the paragraph: each as a GM part, and only where
  that part is empty. The slip only ever held what the GM sent, so a later GM
  reply may replace them; a part the player set stays the player's
  (`Parts.put/3`). The `slip` key is dropped.
  """

  alias TalesForge.Characters.Creation.Parts

  # Named here so the atom exists before `Drafts.Term.open/2`
  # decodes a stored draft with `:safe`.
  @name TalesForge.Characters.Creation.Slip
  @fields [appearance: "look", personality: "carry", line: "paragraph"]

  @doc "The old slip's struct name, still found in drafts stored before slice 5."
  @spec name() :: module()
  def name, do: @name

  @doc "`draft` with the slip's text as GM parts and no `slip` key."
  @spec upgrade(map()) :: map()
  def upgrade(%{parts: parts, conversation: %{slip: %{} = slip} = talk} = draft) do
    writes =
      for {field, key} <- @fields,
          Parts.value(parts, key) == nil,
          do: {key, Map.get(slip, field), nil}

    %{draft | parts: Parts.put_all(parts, writes, :gm), conversation: Map.delete(talk, :slip)}
  end

  def upgrade(%{conversation: %{} = talk} = draft),
    do: %{draft | conversation: Map.delete(talk, :slip)}

  def upgrade(draft), do: draft
end
