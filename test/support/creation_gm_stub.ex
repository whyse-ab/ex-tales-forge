defmodule TalesForge.CreationGmStub do
  @moduledoc """
  A scripted creation GM for tests (`TalesForge.CharacterCreation.Conversation.Adapter`).
  The install function takes the replies in order (decoded maps or `{:error, reason}`)
  and makes the calling test the one that gets `{:creation_gm_request, request}` for
  each call. An empty script answers `{:error, :script_ended}`. Not async-safe.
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
        if match?({:error, _}, reply), do: reply, else: {:ok, reply}

      [] ->
        {:error, :script_ended}
    end
  end

  @doc "A valid `accept` reply for Tin Valley."
  def accept(overrides \\ %{}) do
    Map.merge(
      %{
        "move" => "accept",
        "say" => "Then it is written.",
        "name" => "Senn",
        "people" => "human",
        "class" => "none",
        "origin" => "miner",
        "line" => "A quiet hand off the west road.",
        "paragraph" => "Senn came off the west road with pine needles in his cloak."
      },
      overrides
    )
  end

  @doc "A valid `ask` reply."
  def ask(say \\ "Where did you come from?"), do: %{"move" => "ask", "say" => say}
end
