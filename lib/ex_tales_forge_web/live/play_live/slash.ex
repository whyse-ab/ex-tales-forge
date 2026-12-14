defmodule TalesForgeWeb.PlayLive.Slash do
  @moduledoc """
  Slash command autocomplete in the play input (spike #916, decision 0025).

  When the input starts with `/`, the page shows the commands that the
  engine allows now (`TalesForge.Game.slash_commands/2`) as chips: first the
  verbs, then the targets of the chosen verb. The chips narrow as the player
  types. A tap on a chip, or Tab or Enter on the active chip, fills the
  input. A submitted slash command goes to the fact ledger
  (`TalesForge.Game.slash_command/3`). Other text goes the usual way.

  `config :ex_tales_forge, :slash_commands, true` turns it on. It is off by
  default, so it is off on prod.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [push_event: 3, stream_insert: 3]

  alias TalesForge.Game

  @typedoc "One chip: the text it shows and the input text it fills in."
  @type option :: %{label: String.t(), fill: String.t()}

  @doc "The `:slash` assign: nil when the flag is off or the session has no character."
  @spec init(Ecto.UUID.t(), String.t() | nil) :: map() | nil
  def init(session_id, actor) do
    if Application.get_env(:ex_tales_forge, :slash_commands, false) and is_binary(actor),
      do: %{session_id: session_id, actor: actor, options: [], active: 0}
  end

  @doc "Handles one `slash_*` event of the play page."
  @spec event(Phoenix.LiveView.Socket.t(), String.t(), map()) :: Phoenix.LiveView.Socket.t()
  def event(%{assigns: %{slash: nil}} = socket, _event, _params), do: socket

  def event(socket, "slash_type", %{"message" => text}), do: suggest(socket, text)
  def event(socket, "slash_pick", %{"fill" => fill}), do: fill(socket, fill)
  def event(socket, "slash_key", %{"key" => key}), do: key(socket, key)
  def event(socket, _event, _params), do: socket

  @doc "Runs a submitted slash command on the ledger and shows the engine's reply in the story."
  @spec submit(Phoenix.LiveView.Socket.t(), String.t()) :: Phoenix.LiveView.Socket.t()
  def submit(%{assigns: %{slash: slash}} = socket, text) do
    text = String.trim(text)
    {_outcome, reply} = Game.slash_command(slash.session_id, slash.actor, text)
    id = "slash-#{System.unique_integer([:positive])}"

    socket
    |> stream_insert(:entries, %{id: id <> "-player", role: "player", text: text})
    |> stream_insert(:entries, %{id: id <> "-engine", role: "engine", text: reply})
    |> fill("")
  end

  @doc """
  The chips for the input `text`. Before a whole verb, the chips are the
  allowed verbs that start with the text. After a verb and a space, they are
  the targets of that verb that match the text. A chip that only repeats
  the text does not show.
  """
  @spec options([%{verb: String.t(), targets: [String.t()]}], String.t()) :: [option()]
  def options(allowed, "/" <> _ = text) do
    typed = String.downcase(text)

    allowed
    |> candidates(typed)
    |> Enum.filter(&(String.starts_with?(String.downcase(&1.fill), typed) and &1.fill != text))
  end

  def options(_allowed, _text), do: []

  # The verbs, or the targets of the verb that the text starts with.
  defp candidates(allowed, typed) do
    case Enum.find(allowed, &String.starts_with?(typed, &1.verb <> " ")) do
      nil -> Enum.map(allowed, &verb_option/1)
      %{verb: verb, targets: targets} -> Enum.map(targets, &%{label: &1, fill: "#{verb} #{&1}"})
    end
  end

  defp verb_option(%{verb: verb, targets: []}), do: %{label: verb, fill: verb}
  defp verb_option(%{verb: verb}), do: %{label: verb, fill: verb <> " "}

  defp suggest(%{assigns: %{slash: slash}} = socket, text) do
    options =
      if String.starts_with?(text, "/"),
        do: options(Game.slash_commands(slash.session_id, slash.actor), text),
        else: []

    assign(socket, :slash, %{slash | options: options, active: 0})
  end

  defp fill(socket, text), do: socket |> push_event("slash_fill", %{text: text}) |> suggest(text)

  defp key(%{assigns: %{slash: %{options: []}}} = socket, _key), do: socket
  defp key(socket, "ArrowDown"), do: move(socket, 1)
  defp key(socket, "ArrowUp"), do: move(socket, -1)

  defp key(%{assigns: %{slash: slash}} = socket, _tab_or_enter),
    do: fill(socket, Enum.at(slash.options, slash.active).fill)

  defp move(%{assigns: %{slash: slash}} = socket, step),
    do:
      assign(socket, :slash, %{
        slash
        | active: Integer.mod(slash.active + step, length(slash.options))
      })
end
