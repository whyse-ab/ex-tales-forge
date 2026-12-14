defmodule TalesForge.Characters.Creation.Context do
  @moduledoc """
  A draft with what the checks and the finished sheet need from its
  adventure's rules, worked out once: the rules, the points spent, the race
  modifiers, the final stats, the skill errors, levels and points spent.
  """
  alias TalesForge.Characters.Creation.Draft

  @enforce_keys [:draft]
  defstruct draft: nil,
            rules: %{},
            points_spent: 0,
            modifiers: %{},
            final_stats: %{},
            skill_errors: [],
            skill_levels: %{},
            skill_points_spent: 0

  @type error :: {atom(), String.t()}

  @type t :: %__MODULE__{
          draft: Draft.t(),
          rules: %{required(String.t()) => map()},
          points_spent: integer(),
          modifiers: %{optional(String.t()) => integer()},
          final_stats: %{optional(String.t()) => integer()},
          skill_errors: [error() | false],
          skill_levels: %{optional(String.t()) => pos_integer()},
          skill_points_spent: non_neg_integer()
        }

  @doc "The point-buy limits: `{budget, min, max}`."
  @spec point_buy(t()) :: {integer(), integer(), integer()}
  def point_buy(%__MODULE__{rules: rules}) do
    %{"budget" => budget, "min" => lo, "max" => hi} = rules["creation"]["point_buy"]
    {budget, lo, hi}
  end
end

defmodule TalesForge.Characters.Creation.Checks do
  @moduledoc """
  The checks a draft must pass before play, as pure functions of a
  `TalesForge.Characters.Creation.Context`. Each returns an error or `false`.
  """
  alias TalesForge.Characters.Creation.{Context, Options}

  @doc "Every error for the draft in `ctx`, in a fixed order (empty when it passes)."
  @spec errors(Context.t()) :: [Context.error()]
  def errors(%Context{} = ctx) do
    [name(ctx), budget(ctx), rolled(ctx), race_picks(ctx)]
    |> Kernel.++(stat_ranges(ctx))
    |> Kernel.++(ctx.skill_errors)
    |> Enum.filter(& &1)
  end

  defp name(%Context{draft: draft}), do: draft.name == "" && {:name, "type a name"}

  # A stored draft whose model is "from_text" (the deleted description model)
  # is no longer budget-checked: only "point_buy" is.
  defp budget(%Context{draft: draft, points_spent: spent} = ctx) do
    {budget, _lo, _hi} = Context.point_buy(ctx)

    (draft.model == "point_buy" and spent > budget) &&
      {:stats, "#{budget} points at most; #{spent} spent"}
  end

  defp rolled(%Context{draft: draft}) do
    (draft.model == "stat_roll" and draft.base_stats != draft.rolled_stats) &&
      {:stats, "the stats must be the rolled stats"}
  end

  defp race_picks(%Context{draft: draft, rules: rules}) do
    case Options.race_choice(rules["creation"], draft.race) do
      %{"count" => count} when length(draft.race_picks) != count ->
        {:race_picks, "choose #{count} stats for the #{draft.race} bonus"}

      _ ->
        false
    end
  end

  defp stat_ranges(%Context{draft: draft, modifiers: modifiers} = ctx) do
    {_budget, lo, hi} = Context.point_buy(ctx)

    for {stat, value} <- ctx.final_stats do
      (value < lo or value > hi) &&
        {:stats,
         "#{stat} would be #{value} after the #{draft.race} modifier " <>
           "(#{signed(Map.get(modifiers, stat, 0))}); it must be #{lo}–#{hi}"}
    end
  end

  defp signed(n) when n >= 0, do: "+#{n}"
  defp signed(n), do: "#{n}"
end
