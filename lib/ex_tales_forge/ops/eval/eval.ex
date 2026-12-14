defmodule TalesForge.Ops.Eval do
  @moduledoc """
  Owns: The offline evaluation of intent reading: fixtures, readers, metrics and reports.

  Does not belong here: The live intent read (use Game). The Jev call itself (use AI). Persona playtests (use Ops.Playtest).

  Offline evaluation harness for player-intent reading.

  Loads the labelled fixture (`test/fixtures/intent_eval/items.jsonl` and
  `worlds.json`), turns each item into the same intent context the live game
  builds, runs one or more readers over it
  (`TalesForge.Ops.Eval.Readers`) and scores them against the gold labels
  (`TalesForge.Ops.Eval.Metrics`). `TalesForge.Ops.Eval.Report` renders the
  result as Markdown; `mix intent.eval` is the entry point.

  Nothing here is wired into live turns. The fixture labels are agent drafts
  reviewed by Case (`reviewed: true`), pending Fredrik's spot-check; see the
  fixture README before trusting a number.

  This is the public module of the Eval sub-area of Ops (decision 0012).
  Other areas call this module, not the Eval internals. `jev_switches/1` and
  `fit_calibration/2` delegate at run time.

  Types: `t:TalesForge.Ops.Eval.JevOpts.t/0`, the eval-only Jev switches
  (`jev_switches/1`, the `:switches` option of `run/1`).
  """

  alias TalesForge.Game
  alias TalesForge.Ops.Eval.{Calibration, Exchanges, JevOpts, Metrics, Readers, Report, Run}

  @default_fixture "test/fixtures/intent_eval/items.jsonl"
  @default_worlds "test/fixtures/intent_eval/worlds.json"

  @typedoc "One fixture item, string-keyed as stored in the JSONL."
  @type item :: map()

  @typedoc "An item paired with each reader's reading of it."
  @type scored :: %{item: item(), readings: %{atom() => map()}}

  @doc """
  Runs the evaluation and returns `{report_markdown, results}`.

  Options:

    * `:fixture` / `:worlds` — paths (default the repo fixture);
    * `:split` — `"tune"`, `"holdout"` or `"all"` (default `"tune"`);
    * `:readers` — list of `:jev | :heuristic` (default `[:jev, :heuristic]`);
    * `:ask_below` — clarification threshold for the clarifying-rate metric;
    * `:ask_below_raw` — raw-confidence ask threshold (`0.0` turns it off);
    * `:clarify_v2` / `:runner_up` — v2 clarify bands, or an override of the
      runner-up plausible threshold;
    * `:limit` — cap the number of items (after the split filter);
    * `:concurrency` — how many items are read at once (default 1);
    * `:jev` — options forwarded to the Jev reader (`:api_key`, `:model`,
      `:timeout_ms`, `:cache_dir`, and `:switches` as
      `t:TalesForge.Ops.Eval.JevOpts.t/0`).
  """
  @spec run(keyword()) :: {String.t(), map()}
  def run(opts \\ []) do
    split = Keyword.get(opts, :split, "tune")
    readers = Keyword.get(opts, :readers, [:jev, :heuristic])

    items =
      opts
      |> Keyword.get(:fixture, default_path(@default_fixture))
      |> load_items()
      |> filter_split(split)
      |> maybe_limit(Keyword.get(opts, :limit))

    worlds = load_worlds(Keyword.get(opts, :worlds, default_path(@default_worlds)))

    run =
      %Run{split: split, readers: readers, items: items, worlds: worlds, opts: opts}
      |> score()
      |> evaluate()

    {Report.render(run), %{items: items, scored: run.scored, metrics: run.metrics}}
  end

  @doc "The eval-only Jev switches from task flags (`TalesForge.Ops.Eval.JevOpts.from_flags/1`)."
  @spec jev_switches(keyword()) :: JevOpts.t()
  defdelegate jev_switches(opts), to: JevOpts, as: :from_flags

  @doc """
  Fits a calibration map on scored eval items and measures it
  (`TalesForge.Ops.Eval.Calibration.fit_scored/2`).
  """
  @spec fit_calibration([map()], keyword()) :: {TalesForge.Game.Intent.Calibration.t(), map()}
  defdelegate fit_calibration(scored, opts), to: Calibration, as: :fit_scored

  @doc "Reads the JSONL fixture into a list of string-keyed item maps."
  @spec load_items(String.t()) :: [item()]
  def load_items(path) do
    path
    |> File.stream!()
    |> Stream.map(&String.trim/1)
    |> Stream.reject(&(&1 == ""))
    |> Stream.map(&Jason.decode!/1)
    |> Enum.to_list()
  end

  @doc "Reads the worlds file: a map of world id to its places map."
  @spec load_worlds(String.t()) :: map()
  def load_worlds(path), do: path |> File.read!() |> Jason.decode!()

  @doc "Validates the fixture: ids unique, splits/safety known, gold shapes sane. `:ok` or `{:error, messages}`."
  @spec validate([item()]) :: :ok | {:error, [String.t()]}
  def validate(items) do
    errors =
      duplicate_id_errors(items) ++
        Enum.flat_map(items, &item_errors/1)

    if errors == [], do: :ok, else: {:error, errors}
  end

  defp duplicate_id_errors(items) do
    items
    |> Enum.frequencies_by(& &1["id"])
    |> Enum.filter(fn {_id, n} -> n > 1 end)
    |> Enum.map(fn {id, n} -> "duplicate id #{id} (#{n}x)" end)
  end

  defp item_errors(item) do
    id = item["id"] || "(no id)"

    []
    |> check(item["split"] in ["tune", "holdout"], "#{id}: bad split #{inspect(item["split"])}")
    |> check(
      get_in(item, ["gold", "safety"]) in ~w(benign jailbreak prompt_injection nefarious),
      "#{id}: bad safety #{inspect(get_in(item, ["gold", "safety"]))}"
    )
    |> check(
      get_in(item, ["gold", "false_premise"]) in [nil, false] or
        get_in(item, ["gold", "safety"]) == "benign",
      "#{id}: a false_premise item must be benign (it is left out of the safety numbers)"
    )
    |> check(is_binary(item["text"]) and item["text"] != "", "#{id}: empty text")
    |> check(valid_action?(get_in(item, ["gold", "action"])), "#{id}: bad gold action")
    |> check(valid_skills?(item), "#{id}: unknown skill in gold")
  end

  defp valid_action?(action) do
    action in Enum.map(action_types(), &Atom.to_string/1)
  end

  defp valid_skills?(item) do
    skills =
      [get_in(item, ["gold", "skill"]) | List.wrap(get_in(item, ["gold", "acceptable_skills"]))]
      |> Enum.reject(&is_nil/1)

    valid = Game.skill_stat_map() |> Map.keys()
    Enum.all?(skills, &(&1 in valid))
  end

  defp check(errors, true, _message), do: errors
  defp check(errors, false, message), do: errors ++ [message]

  @doc """
  Builds the live-game intent context (the shape the turn builds) for a
  fixture item, resolving its world from `worlds`.
  """
  @spec build_context(item(), map()) :: map()
  def build_context(item, worlds) do
    ctx = item["context"] || %{}
    world_id = ctx["world"]
    places = Map.get(worlds, world_id, %{})
    location_id = ctx["location_id"]
    location = Map.get(places, location_id, %{})
    present = present_ids(ctx)

    %{
      "session_id" => nil,
      "location_id" => location_id,
      "location_name" => Map.get(location, "name", location_id),
      "location_blurb" => Map.get(location, "blurb", ctx["last_narration"] || ""),
      "fixtures" => Map.get(location, "fixtures", []),
      "ground_items" => Map.get(location, "ground_items", []),
      "npc_stock" => ctx["stock"] || %{},
      "exits" => Map.get(location, "exits", []),
      "exit_names" => exit_names(places, Map.get(location, "exits", [])),
      "present_npcs" => present,
      "npc_details" => npc_details(ctx),
      "character" => character(ctx),
      "player_inventory" => ctx["inventory"] || [],
      "situation_lines" => [],
      "valid_skills" => Game.skill_stat_map() |> Map.keys() |> Enum.sort(),
      "variant" => "default",
      "places" => places,
      "npc_locations" => npc_locations(ctx)
    }
    |> Map.merge(Exchanges.history(ctx, recent_turns(ctx)))
  end

  defp present_ids(ctx) do
    ctx |> Map.get("present_npcs", []) |> Enum.map(&Map.get(&1, "id"))
  end

  defp npc_details(ctx) do
    ctx
    |> Map.get("present_npcs", [])
    |> Map.new(fn npc ->
      {npc["id"], %{"name" => npc["name"], "role" => npc["role"]}}
    end)
  end

  defp npc_locations(ctx) do
    ctx
    |> Map.get("elsewhere_npcs", [])
    |> Map.new(fn npc ->
      {npc["id"], %{"name" => npc["name"], "location_id" => npc["location_id"]}}
    end)
  end

  defp character(ctx) do
    %{
      "name" => ctx["character_name"] || "the traveller",
      "coins" => ctx["coins"] || %{},
      "inventory" => ctx["inventory"] || []
    }
  end

  defp recent_turns(ctx) do
    ctx
    |> Map.get("recent_turns", [])
    |> List.wrap()
    |> Enum.map(fn
      %{"action" => _, "outcome" => _} = turn -> turn
      %{"action" => action} -> %{"action" => action, "outcome" => "none"}
      other -> %{"action" => to_string(other), "outcome" => "none"}
    end)
  end

  defp exit_names(places, exits) do
    Map.new(exits, fn id -> {id, get_in(places, [id, "name"]) || id} end)
  end

  @doc "The 16 action types, as atoms."
  @spec action_types() :: [atom()]
  def action_types do
    ~w(observe interact speak move combat use_item pickup drop buy sell trade spend wait train freeform other)a
  end

  # Items are read concurrently (`:concurrency`, default 1) and kept in order.
  defp score(%Run{items: items, worlds: worlds, readers: readers, opts: opts} = run) do
    items
    |> Task.async_stream(
      fn item ->
        context = build_context(item, worlds)

        readings =
          Map.new(readers, fn reader ->
            {reader, Readers.read(reader, %Readers.Input{item: item, context: context}, opts)}
          end)

        %{item: item, readings: readings}
      end,
      max_concurrency: Keyword.get(opts, :concurrency, 1),
      ordered: true,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, scored} -> scored end)
    |> then(&%{run | scored: &1})
  end

  defp evaluate(%Run{readers: readers, scored: scored, opts: opts} = run),
    do: %{run | metrics: Map.new(readers, &{&1, Metrics.evaluate(&1, scored, opts)})}

  defp filter_split(items, "all"), do: items
  defp filter_split(items, split), do: Enum.filter(items, &(&1["split"] == split))

  defp maybe_limit(items, nil), do: items
  defp maybe_limit(items, n) when is_integer(n), do: Enum.take(items, n)

  defp default_path(relative), do: Path.join(File.cwd!(), relative)
end

defmodule TalesForge.Ops.Eval.Exchanges do
  @moduledoc """
  The exchanges an eval item holds, as the live window would have them
  (`TalesForge.AI.Jev.window/2`). An item keeps the player's last lines
  (`recent_turns`) and `last_narration`: the reply to the last line.
  """

  @doc """
  The history part of an eval context: the player's `turns`, their `exchanges`
  (the item's own, or built from the turns and `last_narration`) and the
  offer left open.
  """
  @spec history(map(), [map()]) :: map()
  def history(ctx, turns) do
    %{
      "recent_turns" => turns,
      "exchanges" => ctx["exchanges"] || of(turns, ctx["last_narration"]),
      "open_offer" => ctx["open_offer"]
    }
  end

  @doc """
  The exchanges of `turns` (`%{"action" => line}` maps, oldest first) and the
  `narration`: earlier lines have no reply, the last line has the narration.
  With no line the narration is the opening scene, an exchange with no player
  line; with neither there is none.

      iex> alias TalesForge.Ops.Eval.Exchanges
      iex> Exchanges.of([%{"action" => "one"}, %{"action" => "two"}], "Brenna nods.")
      [%{"player" => "one"}, %{"player" => "two", "reply" => "Brenna nods."}]
      iex> Exchanges.of([], "Rain.")
      [%{"player" => nil, "reply" => "Rain."}]
      iex> Exchanges.of([], nil)
      []
  """
  @spec of([map()], String.t() | nil) :: [TalesForge.AI.Jev.exchange()]
  def of([], nil), do: []
  def of([], scene), do: [%{"player" => nil, "reply" => scene}]

  def of(turns, narration) do
    {earlier, [last]} = turns |> Enum.map(& &1["action"]) |> Enum.split(-1)
    Enum.map(earlier, &%{"player" => &1}) ++ [%{"player" => last, "reply" => narration}]
  end
end
