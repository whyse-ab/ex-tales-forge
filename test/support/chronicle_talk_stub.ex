defmodule TalesForge.Game.Chronicle.TalkStub do
  @moduledoc """
  Test adapter of `TalesForge.Game.Chronicle.Talk`. It makes no model call.

    * `read/3` sends `{:jev_read, text, commands}` to the pid in the
      `:chronicle_talk_pid` app env and replies the command for `text` in the
      `:chronicle_talk_reads` map, or `:none`. Like Jev, it picks only from
      `commands`: a mapped command that is not in `commands` gives `:none`.
    * `speak/3` sends `{:llm_speak, system, user}` to that pid and replies
      the next line of the `:chronicle_talk_lines` list (the last line stays),
      or `"The stub narrates."`.
    * Both send `{:talk_opts, opts}` too, so a test can check the session id
      that the model call carries.
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  @impl true
  def read(text, commands, opts) do
    notify({:jev_read, text, commands})
    notify({:talk_opts, opts})

    case Map.fetch(Application.get_env(:ex_tales_forge, :chronicle_talk_reads, %{}), text) do
      {:ok, command} -> if command in commands, do: {:ok, command}, else: :none
      :error -> :none
    end
  end

  @impl true
  def speak(system, user, opts) do
    notify({:llm_speak, system, user})
    notify({:talk_opts, opts})

    case Application.get_env(:ex_tales_forge, :chronicle_talk_lines, []) do
      [] ->
        {:ok, "The stub narrates."}

      [line] ->
        {:ok, line}

      [line | rest] ->
        Application.put_env(:ex_tales_forge, :chronicle_talk_lines, rest)
        {:ok, line}
    end
  end

  defp notify(message) do
    if pid = Application.get_env(:ex_tales_forge, :chronicle_talk_pid), do: send(pid, message)
  end
end
