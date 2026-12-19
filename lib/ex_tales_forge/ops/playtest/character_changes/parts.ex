defmodule TalesForge.Ops.Playtest.CharacterChanges.Field do
  @moduledoc """
  One row of a character's start-versus-end view in
  `TalesForge.Ops.Playtest.CharacterChanges`: a label, the value at the start of the
  run and at its end (both already formatted for display), whether it changed,
  and where the values were read from.

  `status` is `:changed`, `:unchanged`, or `:not_tracked` when today's stored
  state cannot say (then `end_value` is nil and `note` says why).
  """

  @typedoc "Whether the field changed over the run, or cannot be told."
  @type status :: :changed | :unchanged | :not_tracked

  @typedoc "A start-versus-end row."
  @type t :: %__MODULE__{
          key: atom(),
          label: String.t(),
          start_value: String.t() | nil,
          end_value: String.t() | nil,
          status: status(),
          source: String.t(),
          note: String.t() | nil
        }

  @enforce_keys [:key, :label, :status, :source]
  defstruct [:key, :label, :start_value, :end_value, :status, :source, :note]
end

defmodule TalesForge.Ops.Playtest.CharacterChanges.Memory do
  @moduledoc """
  One memory a character gained during a run, with the turn it was written in
  (nil when the turn cannot be told) and who wrote it:

    * `:heard`: the NPC agent heard the player speak to it;
    * `:overheard`: the NPC agent overheard someone;
    * `:world`: a world move (front or `WorldSim`), with a `felt` label;
    * `:unknown`: none of the above could be matched.
  """

  @typedoc "Who wrote the memory."
  @type source :: :heard | :overheard | :world | :unknown

  @typedoc "A memory added during the run."
  @type t :: %__MODULE__{
          turn_number: pos_integer() | nil,
          tick: integer() | nil,
          text: String.t(),
          felt: String.t() | nil,
          source: source()
        }

  @enforce_keys [:text, :source]
  defstruct [:turn_number, :tick, :text, :felt, :source]
end

defmodule TalesForge.Ops.Playtest.CharacterChanges.Character do
  @moduledoc """
  One character's changes over a run: the player character (`kind: :pc`) or an
  NPC (`kind: :npc`). `fields` are the start-versus-end rows that can be read
  from the stored state, `not_tracked` the rows it cannot answer yet, and
  `memories_added` the memories gained during the run, oldest first.
  `changed?` is true when any field changed or a memory was added.
  """

  alias TalesForge.Ops.Playtest.CharacterChanges.{Field, Memory}

  @typedoc "Player character or NPC."
  @type kind :: :pc | :npc

  @typedoc "A character's changes."
  @type t :: %__MODULE__{
          slug: String.t(),
          name: String.t(),
          kind: kind(),
          controller: String.t() | nil,
          fields: [Field.t()],
          not_tracked: [Field.t()],
          memories_added: [Memory.t()],
          changed?: boolean()
        }

  @enforce_keys [:slug, :name, :kind]
  defstruct [
    :slug,
    :name,
    :kind,
    :controller,
    fields: [],
    not_tracked: [],
    memories_added: [],
    changed?: false
  ]
end

defmodule TalesForge.Ops.Playtest.CharacterChanges.Change do
  @moduledoc """
  One entry in a turn of the per-turn timeline: which character changed, what
  kind of change (`:memory`, `:travel`, `:learning`, `:reaction`) and a short
  text for the admin page.
  """

  @typedoc "The kind of change."
  @type kind :: :memory | :travel | :learning | :reaction

  @typedoc "One change in a turn."
  @type t :: %__MODULE__{slug: String.t(), name: String.t(), kind: kind(), text: String.t()}

  @enforce_keys [:slug, :name, :kind, :text]
  defstruct [:slug, :name, :kind, :text]
end

defmodule TalesForge.Ops.Playtest.CharacterChanges.TurnEntry do
  @moduledoc """
  One turn of the per-turn timeline: the turn number and id (for links) and
  the changes recorded for it. Turns without changes are left out.
  """

  alias TalesForge.Ops.Playtest.CharacterChanges.Change

  @typedoc "A turn's changes."
  @type t :: %__MODULE__{
          turn_number: pos_integer() | nil,
          turn_id: String.t() | nil,
          changes: [Change.t()]
        }

  @enforce_keys [:turn_number]
  defstruct [:turn_number, :turn_id, changes: []]
end
