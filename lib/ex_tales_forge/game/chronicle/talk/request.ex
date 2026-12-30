defmodule TalesForge.Game.Chronicle.Talk.Request do
  @moduledoc """
  Jev's typed reading of a request to the keeper (#1356, decision 0158).
  """

  @type t :: :tend_hearth | nil

  @question %{
    question: "Does the speaker ask the keeper to tend the hearth?",
    options: [
      {"tend_hearth",
       "The speaker asks the keeper to stoke or tend the fire in the hearth, directly or by saying that the fire needs tending."}
    ],
    none: "The speaker talks about other things or makes another request."
  }

  @spec read(Ecto.UUID.t(), String.t()) :: t()
  def read(session_id, words) do
    opts = [session_id: session_id]

    answer =
      case Application.fetch_env(:ex_tales_forge, :chronicle_talk) do
        {:ok, adapter} -> adapter.request(words, opts)
        :error -> jev(words, opts)
      end

    case answer do
      {:ok, "tend_hearth"} -> :tend_hearth
      _none -> nil
    end
  end

  @spec jev(String.t(), keyword()) :: {:ok, String.t()} | :none
  def jev(words, opts) do
    case TalesForge.AI.Jev.pick(words, [request: @question],
           purpose: "chronicle_read",
           session_id: opts[:session_id]
         ) do
      {:ok, %{request: request}} when is_binary(request) -> {:ok, request}
      _none -> :none
    end
  end
end
