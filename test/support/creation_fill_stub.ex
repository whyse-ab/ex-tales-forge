defmodule TalesForge.CreationFillStub do
  @moduledoc """
  A scripted fill on Begin for tests (`TalesForge.CharacterCreation.Fill.Adapter`).
  The install function takes the replies in order (decoded maps, or
  `{:error, reason}`) and makes the calling test the one that gets
  `{:creation_fill_request, request, opts}` for each call. An empty script
  answers `{:error, :script_ended}`. A reply `{:hold, reply}` sends
  `{:creation_fill_held, pid}` to the test and waits for `:release` at that
  pid (or forever, to make the call time out). Not async-safe.
  """
  @behaviour TalesForge.CharacterCreation.Fill.Adapter

  import ExUnit.Callbacks, only: [on_exit: 1]

  @doc "Installs the scripted adapter for the current test."
  def install(replies) do
    previous = Application.fetch_env!(:ex_tales_forge, :creation_fill_adapter)
    Application.put_env(:ex_tales_forge, :creation_fill_adapter, __MODULE__)
    :persistent_term.put({__MODULE__, :replies}, replies)
    :persistent_term.put({__MODULE__, :pid}, self())

    on_exit(fn ->
      Application.put_env(:ex_tales_forge, :creation_fill_adapter, previous)
      Application.delete_env(:ex_tales_forge, :creation_fill_timeout_ms)
      :persistent_term.erase({__MODULE__, :replies})
      :persistent_term.erase({__MODULE__, :pid})
    end)
  end

  @impl true
  def fill(request, opts) do
    send(:persistent_term.get({__MODULE__, :pid}), {:creation_fill_request, request, opts})

    case :persistent_term.get({__MODULE__, :replies}, []) do
      [reply | rest] ->
        :persistent_term.put({__MODULE__, :replies}, rest)
        answer(reply)

      [] ->
        {:error, :script_ended}
    end
  end

  defp answer({:hold, reply}) do
    send(:persistent_term.get({__MODULE__, :pid}), {:creation_fill_held, self()})

    receive do
      :release -> answer(reply)
    end
  end

  defp answer({:error, _} = error), do: error
  defp answer(reply), do: {:ok, reply}

  @doc "A reply that fills the pronouns, look and carry."
  def reply(overrides \\ %{}) do
    Map.merge(
      %{
        "pronouns" => "he/him",
        "appearance" => "Broad and weathered, in a grey cloak gone pale with dust.",
        "personality" => "Quiet in company, and slow to trust a stranger."
      },
      overrides
    )
  end
end
