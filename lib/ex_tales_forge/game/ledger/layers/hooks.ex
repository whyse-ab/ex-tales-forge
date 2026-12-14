defmodule TalesForge.Game.Ledger.Layers.Hooks do
  @moduledoc """
  The hook commands of the allowed-commands layers (#899): the `/ask`
  targets and the `offer_lead` moves of the visible layer, the "already
  offered" remove layer, and the hook commands Jev can pick from.
  """

  alias TalesForge.Game.Ledger.Facts
  alias TalesForge.Game.Ledger.Hooks

  @doc "The hook commands of the visible layer: `/ask` and `offer_lead`."
  @spec visible([Facts.row()], String.t(), [String.t()]) :: [Facts.allowed()]
  def visible(rows, actor, people) do
    verb("/ask", ask_targets(rows, people)) ++ verb("offer_lead", Hooks.known(rows, actor))
  end

  # The targets of /ask: "<person> about <hook>" for each perceived person
  # and each hook that person knows.
  defp ask_targets(rows, people) do
    for person <- people,
        hook <- Hooks.known(rows, person),
        do: "#{word(rows, person)} about #{hook}"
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
  The hook commands `actor` can name, for Jev: `offer_lead <hook>` only
  while it is an allowed move for `actor` and `character`, and
  `/ask <person> about <hook>` for every other person and hook.
  """
  @spec named([Facts.row()], String.t(), String.t()) :: [String.t()]
  def named(rows, actor, character) do
    leads = for hook <- moves(rows, actor, character), do: "offer_lead #{hook}"

    asks =
      for person <- Facts.people(rows),
          person != actor,
          hook <- Hooks.hooks(rows),
          do: "/ask #{word(rows, person)} about #{hook.id}"

    ["/leads"] ++ leads ++ asks
  end

  @doc """
  The hooks `actor` can offer `character` now: the hooks it knows, less the
  hooks `character` was offered (the `offer_lead` targets of the merged layers).
  """
  @spec moves([Facts.row()], String.t(), String.t()) :: [String.t()]
  def moves(rows, actor, character) do
    Enum.reject(Hooks.known(rows, actor), &Hooks.offered?(rows, character, &1))
  end

  defp verb(_verb, []), do: []
  defp verb(verb, targets), do: [%{verb: verb, targets: targets}]

  defp word(rows, id), do: String.downcase(Facts.name(rows, id))
end
