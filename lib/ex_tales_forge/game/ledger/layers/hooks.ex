defmodule TalesForge.Game.Ledger.Layers.Hooks do
  @moduledoc """
  The hook commands of the allowed-commands layers (#899): the `/ask`
  targets and the `offer_lead` moves of the visible layer, the "already
  offered" remove layer, and the hook commands Jev can pick from.
  """

  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Hooks
  alias TalesForge.Game.Ledger.Layers

  @doc "The hook commands of the visible layer: `/ask` and `offer_lead`."
  @spec visible([Facts.row()], String.t(), [String.t()]) :: [Facts.allowed()]
  def visible(rows, actor, people) do
    Layers.verb("/ask", ask_targets(rows, people)) ++
      Layers.verb("offer_lead", Hooks.known(rows, actor))
  end

  # The targets of /ask: "<person> about <hook>" for each perceived person
  # and each hook that person knows.
  defp ask_targets(rows, people) do
    for person <- people,
        hook <- Hooks.known(rows, person),
        do: "#{Facts.word(rows, person)} about #{hook}"
  end

  @doc """
  "Hook already offered to this character": the `offer_lead <hook>` moves
  of `actor` for the hooks `character` was offered.
  """
  @spec offered([Facts.row()], String.t(), String.t()) :: [Facts.allowed()]
  def offered(rows, actor, character) do
    for hook <- Hooks.known(rows, actor),
        Hooks.offered?(rows, character, hook),
        do: %{verb: "offer_lead", targets: [hook]}
  end

  @doc """
  The hooks of the `offer_lead` commands in `commands` (the merge of
  `Allowed.allowed/3`). The remove layer above is the only place that
  holds the "already offered" rule: this is the one way to read it.
  """
  @spec offerable([Facts.allowed()]) :: [String.t()]
  def offerable(commands),
    do: for(%{verb: "offer_lead", targets: targets} <- commands, hook <- targets, do: hook)

  @doc """
  The hook commands `actor` can name, for Jev: `offer_lead <hook>` for
  each of `offerable`, and `/ask <person> about <hook>` for every other
  person and hook.
  """
  @spec named([Facts.row()], String.t(), [String.t()]) :: [String.t()]
  def named(rows, actor, offerable) do
    asks =
      for person <- Facts.people(rows),
          person != actor,
          hook <- Hooks.hooks(rows),
          do: "/ask #{Facts.word(rows, person)} about #{hook.id}"

    Enum.map(offerable, &"offer_lead #{&1}") ++ asks
  end
end
