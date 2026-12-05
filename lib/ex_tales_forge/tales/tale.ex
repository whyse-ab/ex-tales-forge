defmodule TalesForge.Tales.Tale do
  @moduledoc """
  One row of "Your tales": a session being played (`kind: :session`) or a
  character draft that has not begun a tale yet (`kind: :draft`).
  `name` is the character's name, `nil` when there is none. `status` says
  where the tale stands; the home page turns it into words.
  """

  @enforce_keys [:kind, :id, :place, :status, :updated_at]
  defstruct [:kind, :id, :adventure_id, :name, :place, :status, :updated_at]

  @type status :: :active | :paused | :ended | :dead | :unfinished

  @type t :: %__MODULE__{
          kind: :session | :draft,
          id: Ecto.UUID.t(),
          adventure_id: String.t() | nil,
          name: String.t() | nil,
          place: String.t(),
          status: status(),
          updated_at: DateTime.t()
        }
end
