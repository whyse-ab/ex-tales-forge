defmodule TalesForge.Game.Chronicle.TalkStub do
  @moduledoc """
  Test adapter of `TalesForge.Game.Chronicle.Talk`. It makes no model call.

    * `read/3` sends `{:jev_read, text, menu}` to the pid in the
      `:chronicle_talk_pid` app env and replies the slot answers for `text`
      in the `:chronicle_talk_reads` map, or `:none`. Like Jev, it picks only
      a verb of `menu`. A mapped value is the slot answers, or a command
      line that the answers would build (`"/buy stew from brenna"`,
      `"/say to brenna"`), read here as the answers.
    * `speak/3` sends `{:llm_speak, system, user}` to that pid and replies
      the next line of the `:chronicle_talk_lines` list (the last line stays),
      or `"The stub narrates."`.
    * `introduced/3` sends `{:jev_names, text, names}` to that pid and
      replies the name for `text` in the `:chronicle_talk_names` map when it
      is one of `names`, or `:none`.
    * All send `{:talk_opts, opts}` too, so a test can check the session id
      that the model call carries.
  """

  @behaviour TalesForge.Game.Chronicle.Talk.Adapter

  alias TalesForge.Game.Chronicle.Commands.Grammar

  @impl true
  def read(text, menu, opts) do
    notify({:jev_read_started, text})
    Process.sleep(Application.get_env(:ex_tales_forge, :chronicle_talk_delay_ms, 0))
    notify({:jev_read, text, menu})
    notify({:talk_opts, opts})

    case Map.fetch(Application.get_env(:ex_tales_forge, :chronicle_talk_reads, %{}), text) do
      {:ok, answers} when is_map(answers) -> {:ok, answers}
      {:ok, line} -> answers(menu, line)
      :error -> :none
    end
  end

  # The slot answers that build `line`: the verb, and each argument as the
  # grammar reads it. `/say to brenna` answers the person brenna.
  defp answers(menu, line) do
    words = String.split(line)

    Enum.find_value(menu.verbs, :none, fn grammar ->
      verb = String.split(grammar.verb)

      if Enum.take(words, length(verb)) == verb do
        {:ok, slots(grammar, Enum.drop(words, length(verb)))}
      end
    end)
  end

  defp slots(%{verb: "/say"} = grammar, ["to" | person]),
    do: %{verb: grammar.verb, person: Enum.join(person, " ")}

  defp slots(%{verb: "/say"} = grammar, _words), do: %{verb: grammar.verb}

  defp slots(grammar, rest) do
    args =
      case Grammar.parse(grammar, String.split(grammar.verb) ++ rest) do
        {:ok, args} -> args
        _clarify -> %{}
      end

    Enum.reduce(grammar.args, %{verb: grammar.verb}, fn arg, answers ->
      case {Grammar.slot(arg.type), args[arg.name]} do
        {nil, _value} -> answers
        {_slot, nil} -> answers
        {slot, {n, item}} when is_integer(n) -> Map.put(answers, slot, "#{n} #{item}")
        {slot, {:all, item}} -> Map.put(answers, slot, item)
        {slot, {:coins, copper}} -> Map.put(answers, slot, "#{copper} copper")
        {slot, value} -> Map.put(answers, slot, value)
      end
    end)
  end

  @impl true
  def introduced(text, names, opts) do
    notify({:jev_names, text, names})
    notify({:talk_opts, opts})
    name = Map.get(Application.get_env(:ex_tales_forge, :chronicle_talk_names, %{}), text)
    if name in names, do: {:ok, name}, else: :none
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
