defmodule ChronicleTyped do
  @moduledoc """
  Test helper for typed slash input: the slash parser builds the `Command`
  (`TalesForge.Game.Chronicle.Commands.parse/2`), and the engine gets the
  `Command` (#995). A known verb with a missing or unclear argument replies
  `{:clarify, reason}` and books nothing. An unknown verb is the refusal
  "unknown command".
  """

  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Command
  alias TalesForge.Game.Chronicle.Commands

  @doc "The reply of the slash `input` of `actor`, as `{:command, %Command{}}` plays it."
  @spec run(Ecto.UUID.t(), String.t(), String.t()) :: term()
  def run(id, actor, input) do
    case request(Chronicle.load(id), actor, input) do
      {:play, %Command{} = command} -> Chronicle.run(id, {:command, command})
      {:play, refuse} -> Chronicle.run(id, refuse)
      {:reply, reply} -> reply
    end
  end

  @doc "As `run/3`, but the reply is `{reply, new_rows}`, as `{:resolve, %Command{}}` plays it."
  @spec resolve(Ecto.UUID.t(), String.t(), String.t()) :: {term(), [Chronicle.row()]}
  def resolve(id, actor, input) do
    before = Chronicle.load(id)

    case request(before, actor, input) do
      {:play, %Command{} = command} ->
        Chronicle.run(id, {:resolve, command})

      {:play, refuse} ->
        reply = Chronicle.run(id, refuse)
        {reply, Enum.drop(Chronicle.load(id), length(before))}

      {:reply, reply} ->
        {reply, []}
    end
  end

  @doc "What plays the slash `input` of `actor` on `rows`: a `Command`, a refusal, or a reply with no play."
  @spec request([Chronicle.row()], String.t(), String.t()) ::
          {:play, Command.t() | tuple()} | {:reply, term()}
  def request(rows, actor, input) do
    case Commands.parse({rows, actor}, input) do
      {:ok, command} -> {:play, command}
      {:clarify, reason} -> {:reply, {:clarify, reason}}
      :error -> {:play, {:refuse, actor, input, "unknown command"}}
    end
  end
end
