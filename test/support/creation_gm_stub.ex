defmodule TalesForge.CreationGmStub do
  @moduledoc """
  A scripted creation GM for tests (`TalesForge.CharacterCreation.Conversation.Adapter`).
  The install function takes the replies in order (decoded maps or `{:error, reason}`)
  and makes the calling test the one that gets `{:creation_gm_request, request}` for
  each call. An empty script answers `{:error, :script_ended}`. A reply
  `{:hold, reply}` sends `{:creation_gm_held, pid}` to the test and waits for
  `:release` at that pid, so the test can act while the GM thinks. Not
  async-safe.
  """
  @behaviour TalesForge.CharacterCreation.Conversation.Adapter

  import ExUnit.Callbacks, only: [on_exit: 1]

  @doc "Installs the scripted adapter for the current test."
  def install(replies) do
    previous = Application.fetch_env!(:ex_tales_forge, :creation_gm_adapter)
    Application.put_env(:ex_tales_forge, :creation_gm_adapter, __MODULE__)
    :persistent_term.put({__MODULE__, :replies}, replies)
    :persistent_term.put({__MODULE__, :pid}, self())

    on_exit(fn ->
      Application.put_env(:ex_tales_forge, :creation_gm_adapter, previous)
      :persistent_term.erase({__MODULE__, :replies})
      :persistent_term.erase({__MODULE__, :pid})
    end)
  end

  @impl true
  def propose(request) do
    send(:persistent_term.get({__MODULE__, :pid}), {:creation_gm_request, request})

    case :persistent_term.get({__MODULE__, :replies}, []) do
      [reply | rest] ->
        :persistent_term.put({__MODULE__, :replies}, rest)
        answer(reply)

      [] ->
        {:error, :script_ended}
    end
  end

  defp answer({:hold, reply}) do
    send(:persistent_term.get({__MODULE__, :pid}), {:creation_gm_held, self()})

    receive do
      :release -> answer(reply)
    end
  end

  defp answer({:error, _} = error), do: error
  defp answer(reply), do: {:ok, reply}

  @doc "A reply that fills every core part, for Tin Valley."
  def fill(overrides \\ %{}) do
    Map.merge(
      %{
        "say" => "Then it is written.",
        "name" => "Senn",
        "people" => "human",
        "class" => "none",
        "origin" => "miner",
        "paragraph" => "Senn came off the west road with pine needles in his cloak."
      },
      overrides
    )
  end

  @doc "A reply with words only."
  def say(say \\ "Where did you come from?"), do: %{"say" => say}
end
