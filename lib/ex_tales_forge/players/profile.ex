defmodule TalesForge.Players.Profile do
  @moduledoc """
  What X tells us at sign-in (`TalesForge.PlayerAuth.X`): the X user id and
  the handle. No email is requested or stored.
  """

  @enforce_keys [:x_user_id, :x_username]
  defstruct [:x_user_id, :x_username]

  @type t :: %__MODULE__{
          x_user_id: String.t(),
          x_username: String.t()
        }
end
