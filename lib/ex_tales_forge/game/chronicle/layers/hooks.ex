defmodule TalesForge.Game.Chronicle.Layers.Hooks do
  @moduledoc """
  The hook commands of the allowed-commands layers (#899): the `/ask`
  targets and the `offer_lead` moves of the visible layer, the "already
  offered" remove layer.
  """

  alias TalesForge.Game.Chronicle.Commands
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Hooks
  alias TalesForge.Game.Chronicle.Layers
  alias TalesForge.Game.Chronicle.Names

  @doc "The hook commands of the visible layer: `/ask` and `offer_lead`."
  @spec visible([Facts.row()], String.t(), [String.t()]) :: [Facts.allowed()]
  def visible(rows, actor, people) do
    Layers.verb(Commands.Ask, ask_targets(rows, actor, people)) ++
      Layers.verb(Commands.OfferLead, Hooks.known(rows, actor))
  end

  # The targets of /ask: "<person> about <topic>" for each perceived person
  # whose name `actor` knows and each hook that person knows.
  defp ask_targets(rows, actor, people) do
    for person <- people,
        Names.knows?(rows, actor, person),
        hook <- Hooks.known(rows, person),
        do: "#{Facts.word(rows, person)} about #{topic_label(hook)}"
  end

  defp topic_label(hook), do: String.replace(hook, "_", " ")

  @doc """
  "Hook already offered to this character": the `offer_lead <hook>` moves
  of `actor` for the hooks `character` was offered.
  """
  @spec offered([Facts.row()], String.t(), String.t()) :: [Facts.allowed()]
  def offered(rows, actor, character) do
    for hook <- Hooks.known(rows, actor),
        Hooks.offered?(rows, character, hook),
        do: %{verb: Commands.OfferLead.grammar().verb, targets: [hook]}
  end

  @doc """
  The hooks of the `offer_lead` commands in `commands` (the merge of
  `Allowed.allowed/3`). The remove layer above is the only place that
  holds the "already offered" rule: this is the one way to read it.
  """
  @spec offerable([Facts.allowed()]) :: [String.t()]
  def offerable(commands) do
    verb = Commands.OfferLead.grammar().verb
    for %{verb: ^verb, targets: targets} <- commands, hook <- targets, do: hook
  end
end
