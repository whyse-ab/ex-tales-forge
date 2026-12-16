defmodule TalesForge.Game.Chronicle.TalkStub do
  @moduledoc """
  Test adapter of `TalesForge.Game.Chronicle.Talk`. It makes no model call.

    * `read/3` sends `{:jev_read, text, menu}` to the pid in the
      `:chronicle_talk_pid` app env and replies the command for `text` in the
      `:chronicle_talk_reads` map, or `:none`. Like Jev, it picks only a verb
      of `menu`: a mapped command whose verb is not offered gives `:none`.
    * `speak/3` sends `{:llm_speak, system, user}` to that pid and replies
      the next line of the `:chronicle_talk_lines` list (the last line stays),
      or `"The stub narrates."`.
    * Both send `{:talk_opts, opts}` too, so a test can check the session id
      that the model call carries.
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  @impl true
  def read(text, menu, opts) do
    notify({:jev_read, text, menu})
    notify({:talk_opts, opts})

    case Map.fetch(Application.get_env(:ex_tales_forge, :chronicle_talk_reads, %{}), text) do
      {:ok, command} -> if offered?(menu, command), do: {:ok, command}, else: :none
      :error -> :none
    end
  end

  defp offered?(menu, command),
    do:
      Enum.any?(menu.verbs, &(command == &1.verb or String.starts_with?(command, &1.verb <> " ")))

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
