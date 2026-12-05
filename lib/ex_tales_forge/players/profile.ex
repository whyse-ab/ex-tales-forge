defmodule TalesForge.Players.Profile do
  @moduledoc """
  What X tells us at sign-in (`TalesForge.PlayerAuth.X`). The affiliation ids
  are used for the admit check only and are not stored.
  """

  @enforce_keys [:x_user_id, :x_username]
  defstruct [:x_user_id, :x_username, :x_name, :email_domain, affiliation_ids: []]

  @type t :: %__MODULE__{
          x_user_id: String.t(),
          x_username: String.t(),
          x_name: String.t() | nil,
          email_domain: String.t() | nil,
          affiliation_ids: [String.t()]
        }
end
