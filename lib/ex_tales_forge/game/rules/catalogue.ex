defmodule TalesForge.Game.Rules.Catalogue.Act do
  @moduledoc """
  One catalogue v2 action (`TalesForge.Game.Rules.Catalogue.apply/2`): the
  resolved `handler` and the player's words (`text`).
  """

  defstruct handler: nil, text: ""

  @type t :: %__MODULE__{handler: struct() | map() | nil, text: String.t()}
end

defmodule TalesForge.Game.Rules.Catalogue do
  @moduledoc """
  The mechanics of the catalogue v2 actions (`JEV_CATALOGUE_V2`, turn
  pipeline design §8 step 5; decision 2026-10-12 "catalogue v2 rules"):

    * `work` — the unskilled wage (`TalesForge.Game.Rules.Economy.unskilled_wage/1`,
      3c per game hour) for the hours worked. Coins only: no skill roll, no
      item, no growth. The turn pays it on the fact ledger (#920).
    * `equip` — the character takes up (or puts away) an item it carries.
    * the manner adverbs (`manner/1`) change the time and the roll.

  A gift is the ledger command `/give` (#920). All functions are pure. The
  tables are **PROVISIONAL**.
  """

  alias TalesForge.Game.Rules.Catalogue.Act
  alias TalesForge.Game.Rules.Economy
  alias TalesForge.World.Clock

  @manners %{
    "quickly" => %{time: 0.5, roll: -2, stealth: false},
    "carefully" => %{time: 1.5, roll: 2, stealth: false},
    "quietly" => %{time: 1.25, roll: 1, stealth: true}
  }

  @no_manner %{time: 1.0, roll: 0, stealth: false}

  # Speech handlers: "quietly" with ask, say or tell is private speech, with
  # no modifier.
  @speech_handlers ~w(speak)

  @unequip ~r/\b(take off|takes off|remove|removes|unequip|sheathe|sheathes|put away|puts away)\b/i

  @doc """
  The modifiers of a manner adverb (PROVISIONAL table): the time factor, the
  roll modifier and the stealth mode. With speech, a manner has no modifier.

      iex> TalesForge.Game.Rules.Catalogue.manner("quickly")
      %{time: 0.5, roll: -2, stealth: false}
      iex> TalesForge.Game.Rules.Catalogue.manner("quietly", "speak")
      %{time: 1.0, roll: 0, stealth: false}
      iex> TalesForge.Game.Rules.Catalogue.manner(nil)
      %{time: 1.0, roll: 0, stealth: false}
  """
  @spec manner(String.t() | atom() | nil, String.t() | nil) :: %{
          time: float(),
          roll: integer(),
          stealth: boolean()
        }
  def manner(manner, handler \\ nil)
  def manner(_manner, handler) when handler in @speech_handlers, do: @no_manner

  def manner(manner, _handler) when is_atom(manner) and not is_nil(manner),
    do: manner(Atom.to_string(manner))

  def manner(manner, _handler), do: Map.get(@manners, manner, @no_manner)

  @doc """
  The ticks of an action after the manner's time factor (at least 1).

      iex> TalesForge.Game.Rules.Catalogue.scale_ticks(4, %{time: 0.5})
      2
      iex> TalesForge.Game.Rules.Catalogue.scale_ticks(1, %{time: 0.5})
      1
  """
  @spec scale_ticks(non_neg_integer(), map()) :: non_neg_integer()
  def scale_ticks(0, _manner), do: 0
  def scale_ticks(ticks, %{time: factor}), do: max(1, round(ticks * factor))

  @doc """
  The wage for `ticks` of work in `world`: the unskilled wage per game hour,
  for each whole hour (at least one).

      iex> TalesForge.Game.Rules.Catalogue.wage(%{}, 8)
      6
      iex> TalesForge.Game.Rules.Catalogue.wage(%{}, 1)
      3
  """
  @spec wage(map(), non_neg_integer()) :: pos_integer()
  def wage(world, ticks) do
    hours = max(1, div(ticks, Clock.ticks_per_hour()))
    Economy.unskilled_wage(world) * hours
  end

  @doc """
  The result of the catalogue v2 action `act` (its handler and the player's
  words) in `world`: `{:ok, details}`, `{:error, reason}` (the action is
  rejected) or `nil` for other handlers. It changes nothing: the turn books
  a wage on the fact ledger.
  """
  @spec apply(map(), Act.t()) :: {:ok, map()} | {:error, String.t()} | nil
  def apply(world, %Act{handler: %{handler: "work", state_hints: hints}}) do
    pay = wage(world, hints["ticks"] || Clock.ticks_per_hour())
    {:ok, %{applied: [%{"kind" => "wage", "copper" => pay}]}}
  end

  def apply(world, %Act{handler: %{handler: "equip", target: target}, text: text}) do
    items = List.wrap(get_in(world, ["character", "inventory"]))

    case item_named(items, target) || item_in_text(text, items) do
      nil ->
        {:error, "The character does not carry that item."}

      item_id ->
        on = not Regex.match?(@unequip, text)
        {:ok, %{applied: [%{"kind" => "equip", "item_id" => item_id, "equipped" => on}]}}
    end
  end

  def apply(_world, %Act{}), do: nil

  defp item_named(items, target) do
    word = String.downcase(target || "")

    Enum.find_value(
      items,
      &if(word in [&1["id"], String.downcase(&1["name"] || "")], do: &1["id"])
    )
  end

  defp item_in_text(text, items) do
    words = text |> String.downcase()

    Enum.find_value(items, fn item ->
      name = String.downcase(item["name"] || item["id"])
      if String.contains?(words, name), do: item["id"]
    end)
  end
end

defmodule TalesForge.Game.Rules.Economy do
  @moduledoc """
  World economy values that come from the labour-anchored price formula
  (`priv/rules/economy.md`, "In Our System"): **1c = ~20 minutes of unskilled
  work**. One hour of unskilled labour goes through the formula:
  60 / 20 = **3 copper per hour**.

  The world config holds the value (`unskilled_wage_copper_per_hour` in the
  adventure front matter, copied to `world_state["economy"]`). A world
  without the key uses the formula. Modifiers for skill, danger and region
  come later (`docs/decisions.md`, 2026-10-12).
  """

  @unskilled_minutes_per_copper 20

  @doc """
  The unskilled hourly wage in copper.

      iex> TalesForge.Game.Rules.Economy.unskilled_wage(%{})
      3
      iex> TalesForge.Game.Rules.Economy.unskilled_wage(%{"economy" => %{"unskilled_wage_copper_per_hour" => 4}})
      4
  """
  @spec unskilled_wage(map()) :: pos_integer()
  def unskilled_wage(world) when is_map(world) do
    case get_in(world, ["economy", "unskilled_wage_copper_per_hour"]) do
      wage when is_integer(wage) and wage > 0 -> wage
      _ -> formula_wage()
    end
  end

  @doc "The wage from the formula: 60 minutes / #{@unskilled_minutes_per_copper} minutes per copper."
  @spec formula_wage() :: pos_integer()
  def formula_wage, do: div(60, @unskilled_minutes_per_copper)
end
