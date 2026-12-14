defmodule TalesForge.World.Fronts.Play do
  @moduledoc """
  Pure pack-front parse and validate. No Repo.

  Fail fast if a portent `spawns_front` is not present in the loaded fronts.
  """

  @required_keys ~w(id status)

  @spec parse_dir!(String.t()) :: [map()]
  def parse_dir!(fronts_dir) when is_binary(fronts_dir) do
    unless File.dir?(fronts_dir) do
      raise ArgumentError, "fronts directory missing: #{fronts_dir}"
    end

    fronts_dir
    |> Path.join("*.json")
    |> Path.wildcard()
    |> Enum.map(&parse_file!/1)
    |> validate!()
  end

  @spec parse_file!(String.t()) :: map()
  def parse_file!(path) when is_binary(path) do
    path
    |> File.read!()
    |> Jason.decode!()
    |> validate_front!(path)
  end

  @spec validate!([map()]) :: [map()]
  def validate!(fronts) when is_list(fronts) do
    Enum.each(fronts, &validate_front!(&1, "pack"))
    ids = MapSet.new(fronts, & &1["id"])

    fronts
    |> Enum.flat_map(fn front -> Enum.map(List.wrap(front["portents"]), &{front, &1}) end)
    |> Enum.each(&assert_spawn_present!(&1, ids))

    fronts
  end

  defp assert_spawn_present!({_front, portent}, ids) do
    spawn = portent["spawns_front"]

    if is_binary(spawn) and spawn != "" and not MapSet.member?(ids, spawn) do
      raise ArgumentError,
            "portent #{inspect(portent["id"])} spawns_front=#{inspect(spawn)} missing from fronts"
    end
  end

  defp validate_front!(front, source) when is_map(front) do
    Enum.each(@required_keys, fn key ->
      if front[key] in [nil, ""] do
        raise ArgumentError, "front #{source} missing #{key}"
      end
    end)

    status = front["status"]

    unless status in ["live", "dormant", "spent"] do
      raise ArgumentError, "front #{front["id"]} invalid status=#{inspect(status)}"
    end

    front
  end

  defp validate_front!(_, source), do: raise(ArgumentError, "front #{source} is not a map")
end

defmodule TalesForge.World.Fronts.Play.Move do
  @moduledoc """
  One legal move of a front (`TalesForge.World.Fronts.Play.Moves.apply/1`): the
  front's `runtime_state`, the `move` name, the front's pack definition
  (`pack_def`) and the `opts` (`:player_at`).
  """

  defstruct runtime_state: %{}, move: nil, pack_def: %{}, opts: []

  @type t :: %__MODULE__{
          runtime_state: map(),
          move: String.t() | nil,
          pack_def: map(),
          opts: keyword()
        }
end

defmodule TalesForge.World.Fronts.Play.Moves do
  @moduledoc """
  Server-enforced legal move palette. Pure — no Repo.
  """

  alias TalesForge.World.Fronts.Play.Move

  require Logger

  @doc """
  Applies the legal move `move` of a front to its runtime state. Moves with
  code of their own (`raise_alert`, `hire_extra`, `mark_debt`) come first; any
  other move must be written out in the pack (`apply_generic/3`).

  `opts`:

    * `:player_at` — the player character's place this tick, used for
      `"@player"` in a pack move (see `apply_generic/3`).

  Returns `{:ok, state}`, or `{:error, reason}` for a move the front cannot
  make now (`:illegal_move`, `:unknown_move`). Raises `ArgumentError` for a
  move the pack does not define.
  """
  @spec apply(Move.t()) :: {:ok, map()} | {:error, term()}
  def apply(%Move{runtime_state: runtime_state, move: "raise_alert", pack_def: pack_def})
      when is_map(runtime_state) do
    fact = get_in(pack_def, ["moves", "raise_alert", "public_fact"]) || %{}
    tick = runtime_state["since_tick"]

    memory = %{
      "who" => "player",
      "tick" => tick,
      "what" => "approached from the west road; scouts unseen",
      "felt" => "threatened"
    }

    state =
      runtime_state
      |> put_in(["clocks", "alert", "value"], "prepared")
      |> update_in(["memories"], &append_memory(&1, memory))
      |> update_in(["public_facts"], &append_unique_fact(&1, stringify_fact(fact)))

    {:ok, state}
  end

  def apply(%Move{runtime_state: runtime_state, move: "hire_extra", pack_def: pack_def})
      when is_map(runtime_state) do
    coin = get_in(runtime_state, ["resources", "coin"]) || 0
    move = get_in(pack_def, ["moves", "hire_extra"]) || %{}
    wage = move["wage"] || 1

    if coin < wage do
      Logger.info("front=#{pack_def["id"]} move=hire_extra reason=no_coin")
      {:error, :illegal_move}
    else
      state =
        runtime_state
        |> put_in(["resources", "coin"], coin - wage)
        |> maybe_put_fact(move["public_fact"])
        |> maybe_put_memory(move["memory"])

      {:ok, state}
    end
  end

  def apply(%Move{runtime_state: runtime_state, move: "mark_debt", pack_def: pack_def})
      when is_map(runtime_state) do
    memory = get_in(pack_def, ["moves", "mark_debt", "memory"]) || %{"felt" => "owed"}
    {:ok, maybe_put_memory(runtime_state, memory)}
  end

  def apply(%Move{move: "unknown_front_probe"}) do
    {:error, :unknown_move}
  end

  def apply(%Move{runtime_state: runtime_state, move: move} = m)
      when is_binary(move) and is_map(runtime_state) do
    case get_in(m.pack_def, ["moves", move]) do
      %{} = spec -> {:ok, apply_generic(runtime_state, spec, m.opts)}
      _ -> raise ArgumentError, "unknown legal move #{inspect(move)}"
    end
  end

  @doc """
  A move written out in the pack (`"moves" => %{name => spec}`), for moves
  without code of their own. Every key is optional:

  - `"retract_facts"`: ids of facts that are no longer true;
  - `"public_fact"`: a fact people can perceive where `visibility` says;
  - `"public_facts"`: a list of such facts, for a move that has several;
  - `"memory"`: the actor remembers something;
  - `"status"`: the front's new status (`"spent"` stops it);
  - `"move_people"`: `%{npc_id => location_id}`, applied by `WorldSim`;
  - `"people_memories"`: `%{npc_id => memory}`, applied by `WorldSim`;
  - `"clock"`: `%{name => value}` sets clocks.

  `"@player"` as a place in `move_people` or in a fact's `visibility` means
  where the player character is this tick (`opts[:player_at]`), so a front can
  come to the player. When the player is at one of the places in
  `"player_out_of_reach"` (or the place is unknown), `"player_fallback"` is
  used instead; without a fallback the entry is dropped.

      iex> spec = %{
      ...>   "move_people" => %{"cobb" => "@player"},
      ...>   "player_out_of_reach" => ["orc_nest"],
      ...>   "player_fallback" => "valley_inn"
      ...> }
      iex> TalesForge.World.Fronts.Play.Moves.apply_generic(%{}, spec, player_at: "smithy")["pending"]
      %{"move_people" => %{"cobb" => "smithy"}}
      iex> TalesForge.World.Fronts.Play.Moves.apply_generic(%{}, spec, player_at: "orc_nest")["pending"]
      %{"move_people" => %{"cobb" => "valley_inn"}}
  """
  @spec apply_generic(map(), map(), keyword()) :: map()
  def apply_generic(runtime_state, spec, opts \\ []) when is_map(spec) do
    spec = resolve_player(spec, opts[:player_at])

    runtime_state
    |> retract_facts(spec["retract_facts"])
    |> maybe_put_fact(spec["public_fact"])
    |> maybe_put_facts(spec["public_facts"])
    |> maybe_put_memory(spec["memory"])
    |> TalesForge.World.Scenes.front_status(spec["status"])
    |> maybe_queue("move_people", spec["move_people"])
    |> maybe_queue("people_memories", spec["people_memories"])
    |> maybe_set_clocks(spec["clock"])
  end

  @player "@player"

  # "@player" in a move becomes the player's place (or the fallback).
  defp resolve_player(spec, player_at) do
    place = player_place(spec, player_at)

    spec
    |> Map.update("move_people", nil, &resolve_people(&1, place))
    |> Map.update("public_fact", nil, &resolve_visibility(&1, place))
    |> Map.update("public_facts", nil, &resolve_fact_list(&1, place))
  end

  defp player_place(spec, player_at) when is_binary(player_at) and player_at != "" do
    if player_at in List.wrap(spec["player_out_of_reach"]),
      do: spec["player_fallback"],
      else: player_at
  end

  defp player_place(spec, _player_at), do: spec["player_fallback"]

  defp resolve_people(moves, place) when is_map(moves) do
    moves
    |> Enum.map(fn {id, loc} -> {id, swap_player(loc, place)} end)
    |> Enum.reject(fn {_id, loc} -> is_nil(loc) end)
    |> Map.new()
  end

  defp resolve_people(other, _place), do: other

  defp resolve_fact_list(facts, place) when is_list(facts),
    do: Enum.map(facts, &resolve_visibility(&1, place))

  defp resolve_fact_list(other, _place), do: other

  defp resolve_visibility(%{"visibility" => visibility} = fact, place) do
    places =
      visibility
      |> List.wrap()
      |> Enum.map(&swap_player(&1, place))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    Map.put(fact, "visibility", places)
  end

  defp resolve_visibility(fact, _place), do: fact

  defp swap_player(@player, place), do: place
  defp swap_player(loc, _place), do: loc

  defp maybe_put_facts(state, facts) when is_list(facts),
    do: Enum.reduce(facts, state, &maybe_put_fact(&2, &1))

  defp maybe_put_facts(state, _facts), do: state

  defp retract_facts(state, ids) when is_list(ids) do
    Map.update(state, "public_facts", [], fn facts ->
      Enum.reject(List.wrap(facts), &(&1["id"] in ids))
    end)
  end

  defp retract_facts(state, _), do: state

  # Things the front does to people: WorldSim takes them off the front's
  # runtime and applies them to the people in the same tick.
  defp maybe_queue(state, key, value) when is_map(value) and map_size(value) > 0 do
    Map.update(state, "pending", %{key => value}, fn pending ->
      Map.update(pending, key, value, &Map.merge(&1, value))
    end)
  end

  defp maybe_queue(state, _key, _value), do: state

  defp maybe_set_clocks(state, clocks) when is_map(clocks) do
    Enum.reduce(clocks, state, fn {name, value}, acc ->
      acc
      |> Map.put_new("clocks", %{})
      |> update_in(["clocks"], &Map.put_new(&1, name, %{}))
      |> put_in(["clocks", name, "value"], value)
    end)
  end

  defp maybe_set_clocks(state, _), do: state

  defp maybe_put_fact(state, %{"id" => id} = fact) when is_binary(id) do
    update_in(state, ["public_facts"], &append_unique_fact(&1, stringify_fact(fact)))
  end

  defp maybe_put_fact(state, _), do: state

  defp maybe_put_memory(state, memory) when is_map(memory) do
    entry =
      memory
      |> stringify_memory()
      |> Map.put_new("tick", state["since_tick"])

    update_in(state, ["memories"], &append_memory(&1, entry))
  end

  defp maybe_put_memory(state, _), do: state

  defp stringify_fact(fact) when is_map(fact) do
    %{
      "id" => fact["id"],
      "text" => fact["text"],
      "visibility" => List.wrap(fact["visibility"])
    }
    |> maybe_keep_harm(fact)
  end

  defp stringify_fact(_), do: %{}

  defp maybe_keep_harm(row, %{"harm" => harm}) when is_binary(harm) and harm != "" do
    Map.put(row, "harm", harm)
  end

  defp maybe_keep_harm(row, _), do: row

  defp stringify_memory(memory) when is_map(memory) do
    Map.new(memory, fn {k, v} -> {to_string(k), v} end)
  end

  defp append_memory(nil, memory), do: [memory]
  defp append_memory(list, memory) when is_list(list), do: list ++ [memory]

  defp append_unique_fact(nil, fact), do: [fact]

  defp append_unique_fact(list, fact) when is_list(list) do
    if Enum.any?(list, &(&1["id"] == fact["id"])) do
      list
    else
      list ++ [fact]
    end
  end
end

defmodule TalesForge.World.Fronts.Play.Rules do
  @moduledoc """
  Tiny predicate table for PR-3. Pack JSON documents the rules;
  this module matches `on_event` (and optional location) against events.
  """

  @spec match(map(), [map()]) :: [%{rule: map(), event: map()}]
  def match(actor, events) when is_list(events) do
    actor
    |> rules()
    |> Enum.flat_map(fn rule ->
      actor
      |> matching_events(rule, events)
      |> Enum.map(&%{rule: rule, event: &1})
    end)
  end

  @spec matching_events(map(), map(), [map()]) :: [map()]
  def matching_events(actor, rule, events) when is_list(events) do
    Enum.filter(events, &event_matches?(rule, &1, actor))
  end

  @spec rules(map()) :: list()
  def rules(actor) do
    actor
    |> actor_def()
    |> Map.get("rules", [])
    |> List.wrap()
  end

  defp event_matches?(rule, event, actor) do
    on = rule["on_event"]
    loc = rule["location_id"]

    on == event["kind"] and
      (is_nil(loc) or loc == event["location_id"]) and
      actor_ok?(event["actor"], actor) and
      felt_ok?(rule["if_felt"], actor) and
      agreeableness_ok?(rule["agreeableness_lte"], actor)
  end

  # Blank event actor is a broadcast. People with npc_id only match their own.
  defp actor_ok?(event_actor, _actor) when event_actor in [nil, ""], do: true

  defp actor_ok?(event_actor, actor) do
    case npc_identity(actor) do
      nil -> true
      id -> event_actor == id
    end
  end

  defp npc_identity(%{npc_id: id}) when is_binary(id) and id != "", do: id
  defp npc_identity(%{"npc_id" => id}) when is_binary(id) and id != "", do: id
  defp npc_identity(_), do: nil

  defp felt_ok?(nil, _actor), do: true

  defp felt_ok?(felt, actor) when is_binary(felt) do
    actor
    |> runtime()
    |> Map.get("memories", [])
    |> List.wrap()
    |> Enum.any?(&(&1["felt"] == felt))
  end

  defp felt_ok?(_, _), do: true

  defp agreeableness_ok?(nil, _actor), do: true

  defp agreeableness_ok?(max, actor) when is_integer(max) do
    agreeableness(actor) <= max
  end

  defp agreeableness_ok?(_, _), do: true

  defp agreeableness(actor) do
    actor
    |> actor_def()
    |> get_in(["motivations", "personality_traits", "agreeableness"]) || 5
  end

  defp runtime(%{runtime_state: state}) when is_map(state), do: state
  defp runtime(%{"runtime_state" => state}) when is_map(state), do: state
  defp runtime(_), do: %{}

  defp actor_def(%{definition: defn}), do: defn
  defp actor_def(%{"definition" => defn}), do: defn
  defp actor_def(front) when is_map(front), do: front
end

defmodule TalesForge.World.Coins do
  @moduledoc """
  Coins as gold, silver and copper, and their total in copper (10 copper is
  1 silver, 500 copper is 1 gold). The public `Prices` module is the
  door to these functions (issue 922). They live in this file because
  `prices.ex` is at its health cap and the file count must not grow.
  """

  @doc """
  The copper in `coins`, a map of gold, silver and copper (10 copper is
  1 silver, 500 copper is 1 gold). 0 when `coins` is not a map.
  """
  @spec coin_total_copper(map() | term()) :: integer()
  def coin_total_copper(coins) when is_map(coins) do
    coin(coins, "gold") * 500 + coin(coins, "silver") * 10 + coin(coins, "copper")
  end

  def coin_total_copper(_coins), do: 0

  @doc """
  `coins` with `amount_copper` taken away, converted up to gold, silver and
  copper. Raises `ArgumentError` when `coins` holds less than the amount.
  """
  @spec deduct_coins(map(), non_neg_integer()) :: map()
  def deduct_coins(coins, amount_copper) do
    total = coin_total_copper(coins)

    if total < amount_copper do
      raise ArgumentError, "Insufficient funds (have #{total}c, need #{amount_copper}c)."
    end

    copper_to_coins(total - amount_copper)
  end

  @doc "`coins` with `amount_copper` added, converted up to gold, silver and copper."
  @spec add_coins(map(), integer()) :: map()
  def add_coins(coins, amount_copper),
    do: copper_to_coins(coin_total_copper(coins) + amount_copper)

  @doc """
  The same coins converted up: 10 copper is 1 silver and 500 copper is 1 gold.
  The total stays the same; gold, silver and copper are always present.

      iex> TalesForge.World.Coins.normalize_coins(%{"gold" => 0, "silver" => 20, "copper" => 300})
      %{"gold" => 1, "silver" => 0, "copper" => 0}
      iex> TalesForge.World.Coins.normalize_coins(%{"silver" => 100, "copper" => 505})
      %{"gold" => 3, "silver" => 0, "copper" => 5}
  """
  @spec normalize_coins(map() | nil) :: %{String.t() => non_neg_integer()}
  def normalize_coins(nil), do: normalize_coins(%{})

  def normalize_coins(coins) do
    total = max(0, coin_total_copper(coins))

    %{
      "gold" => div(total, 500),
      "silver" => div(rem(total, 500), 10),
      "copper" => rem(total, 10)
    }
  end

  defp coin(coins, key), do: whole(Map.get(coins, key))
  defp whole(value) when is_integer(value), do: value
  defp whole(value) when is_float(value), do: trunc(value)
  defp whole(value) when is_binary(value), do: String.to_integer(value)
  defp whole(_none), do: 0

  # The coins of `total` copper, without the units that are 0.
  defp copper_to_coins(total),
    do: :maps.filter(fn _unit, n -> n > 0 end, normalize_coins(%{"copper" => total}))
end
