defmodule TalesForge.Ops.Playtest.CharacterChanges.RunMetrics do
  @moduledoc """
  The per-run numbers behind the batch summary
  (`TalesForge.Ops.Playtest.CharacterChanges.Summary.run_metrics/1`):

    * `memories_added`: memories gained by any character during the run;
    * `npcs_changed`: NPCs with at least one change (field or memory);
    * `npcs_attitude_changed`: NPCs whose Jev stance or relationship score
      toward the player character changed;
    * `stance_changed?`: some NPC's latest kept Jev stance toward the player
      character is not the neutral it starts from;
    * `relationship_changed?`: some NPC's relationship score (its fact)
      moved off 0.0;
    * `attitude_changed?`: either of the two;
    * `reactions_tracked?`: the run has Jev NPC reactions at all (old runs
      only), so a false `stance_changed?` means something.
  """

  @typedoc "Per-run character-change numbers."
  @type t :: %__MODULE__{
          memories_added: non_neg_integer(),
          npcs_changed: non_neg_integer(),
          npcs_attitude_changed: non_neg_integer(),
          stance_changed?: boolean(),
          relationship_changed?: boolean(),
          attitude_changed?: boolean(),
          reactions_tracked?: boolean()
        }

  defstruct memories_added: 0,
            npcs_changed: 0,
            npcs_attitude_changed: 0,
            stance_changed?: false,
            relationship_changed?: false,
            attitude_changed?: false,
            reactions_tracked?: false
end

defmodule TalesForge.Ops.Playtest.CharacterChanges.Summary do
  @moduledoc """
  Character changes over a batch of runs:

    * `runs`: runs summarised;
    * `attitude_changed`, `attitude_changed_share`: runs (and their share)
      where an NPC's attitude toward the player character changed, by Jev
      stance or relationship score; `stance_changed` and
      `relationship_changed` count the two signals apart;
    * `reaction_runs`: runs that had Jev NPC reactions at all;
    * `memories_median`, `memories_mean`: memories added per run;
    * `npcs_changed_median`, `npcs_changed_mean`: NPCs with any change per run;
    * `attitude_npcs_median`, `attitude_npcs_mean`: NPCs per run whose attitude
      toward the player character changed (the share above is near 100% once
      NPC reactions are on; this tells runs apart).

  Shares, medians and means are nil for an empty batch.

  This module also builds the summaries: `run_metrics/1` for one run,
  `summarize/1` for a list of runs, `batches/1` for the admin playtest index
  page, and `series_summary/1` for the rpc console.
  """

  import Ecto.Query

  alias TalesForge.Ops.Playtest.CharacterChanges
  alias TalesForge.Ops.Playtest.CharacterChanges.RunMetrics
  alias TalesForge.Repo
  alias TalesForge.Schemas.PlaytestRun

  @typedoc "Batch summary."
  @type t :: %__MODULE__{
          runs: non_neg_integer(),
          attitude_changed: non_neg_integer(),
          attitude_changed_share: float() | nil,
          stance_changed: non_neg_integer(),
          relationship_changed: non_neg_integer(),
          reaction_runs: non_neg_integer(),
          memories_median: float() | nil,
          memories_mean: float() | nil,
          npcs_changed_median: float() | nil,
          npcs_changed_mean: float() | nil,
          attitude_npcs_median: float() | nil,
          attitude_npcs_mean: float() | nil
        }

  defstruct runs: 0,
            attitude_changed: 0,
            attitude_changed_share: nil,
            stance_changed: 0,
            relationship_changed: 0,
            reaction_runs: 0,
            memories_median: nil,
            memories_mean: nil,
            npcs_changed_median: nil,
            npcs_changed_mean: nil,
            attitude_npcs_median: nil,
            attitude_npcs_mean: nil

  @doc """
  The per-run numbers behind the batch summary (`RunMetrics`): memories added,
  NPCs with any change, and whether (and for how many NPCs) an NPC's attitude
  toward the player character changed (Jev stance off neutral, or relationship
  score off 0.0).
  """
  @spec run_metrics(CharacterChanges.t()) :: RunMetrics.t()
  def run_metrics(%CharacterChanges{} = changes) do
    npcs = Enum.filter(changes.characters, &(&1.kind == :npc))
    attitude = Enum.filter(npcs, &attitude_changed?/1)
    stance? = Enum.any?(npcs, &field_changed?(&1, :stance))
    relationship? = Enum.any?(npcs, &field_changed?(&1, :relationship))

    %RunMetrics{
      memories_added: memories_added(changes.characters),
      npcs_changed: Enum.count(npcs, & &1.changed?),
      npcs_attitude_changed: length(attitude),
      stance_changed?: stance?,
      relationship_changed?: relationship?,
      attitude_changed?: stance? or relationship?,
      reactions_tracked?: changes.reactions_tracked?
    }
  end

  defp memories_added(characters),
    do: characters |> Enum.map(&length(&1.memories_added)) |> Enum.sum()

  defp attitude_changed?(npc),
    do: field_changed?(npc, :stance) or field_changed?(npc, :relationship)

  defp field_changed?(character, key),
    do: Enum.any?(character.fields, &(&1.key == key and &1.status == :changed))

  @doc """
  Summarises a batch of runs (`TalesForge.Ops.Playtest.CharacterChanges` or `RunMetrics`): the share of runs where
  an NPC's attitude toward the player character changed, NPCs whose attitude
  changed per run, memories added per run and NPCs with any change per run
  (median and mean).

      iex> alias TalesForge.Ops.Playtest.CharacterChanges.RunMetrics
      iex> s = TalesForge.Ops.Playtest.CharacterChanges.Summary.summarize([
      ...>   %RunMetrics{memories_added: 4, npcs_changed: 2, attitude_changed?: true, stance_changed?: true},
      ...>   %RunMetrics{memories_added: 0, npcs_changed: 0}
      ...> ])
      iex> {s.runs, s.attitude_changed_share, s.memories_median, s.npcs_changed_mean}
      {2, 0.5, 2.0, 1.0}
  """
  @spec summarize([CharacterChanges.t() | RunMetrics.t()]) :: t()
  def summarize(runs) when is_list(runs) do
    metrics = Enum.map(runs, &to_metrics/1)
    n = length(metrics)
    attitude = Enum.count(metrics, & &1.attitude_changed?)

    counts = %{
      runs: n,
      attitude_changed: attitude,
      attitude_changed_share: if(n > 0, do: attitude / n),
      stance_changed: Enum.count(metrics, & &1.stance_changed?),
      relationship_changed: Enum.count(metrics, & &1.relationship_changed?),
      reaction_runs: Enum.count(metrics, & &1.reactions_tracked?)
    }

    struct!(__MODULE__, Map.merge(counts, averages(metrics)))
  end

  # The median and mean field of the summary for each per-run number.
  @averages [
    {:memories_median, :memories_mean, :memories_added},
    {:npcs_changed_median, :npcs_changed_mean, :npcs_changed},
    {:attitude_npcs_median, :attitude_npcs_mean, :npcs_attitude_changed}
  ]

  defp averages(metrics) do
    @averages
    |> Enum.flat_map(fn {median_key, mean_key, key} ->
      values = Enum.map(metrics, &Map.fetch!(&1, key))
      [{median_key, median(values)}, {mean_key, mean(values)}]
    end)
    |> Map.new()
  end

  defp to_metrics(%RunMetrics{} = m), do: m
  defp to_metrics(%CharacterChanges{} = changes), do: run_metrics(changes)

  @doc """
  Character-change summaries of playtest runs grouped by batch: the series tag
  in the notes (`series=NAME variant=V`, see `TalesForge.Ops.Playtest.Series`)
  makes the label `"NAME · V"`; other runs are `"not in a series"`. Running
  runs and runs without a played turn are left out. Batches come newest first.
  """
  @spec batches([PlaytestRun.t()]) :: [
          %{label: String.t(), summary: t(), last_started_at: DateTime.t() | nil}
        ]
  def batches(runs) when is_list(runs) do
    runs = Enum.filter(runs, &played?/1)
    changes = runs |> Enum.map(& &1.game_session_id) |> CharacterChanges.for_sessions()

    runs
    |> Enum.group_by(&batch_label(&1.notes))
    |> Enum.map(fn {label, group} -> batch(label, group, changes) end)
    |> Enum.sort_by(&sort_key/1, :desc)
  end

  defp played?(run), do: run.status != "running" and (run.turns_played || 0) > 0

  defp batch(label, group, changes) do
    %{
      label: label,
      summary: group |> Enum.map(&Map.fetch!(changes, &1.game_session_id)) |> summarize(),
      last_started_at: group |> Enum.map(& &1.started_at) |> Enum.max(DateTime, fn -> nil end)
    }
  end

  defp sort_key(%{last_started_at: nil}), do: nil
  defp sort_key(%{last_started_at: at}), do: DateTime.to_unix(at)

  @doc """
  The batch label of a run's notes.

      iex> TalesForge.Ops.Playtest.CharacterChanges.Summary.batch_label("series=ab-1 variant=default · retry")
      "ab-1 · default"
      iex> TalesForge.Ops.Playtest.CharacterChanges.Summary.batch_label("started from admin")
      "not in a series"
  """
  @spec batch_label(String.t() | nil) :: String.t()
  def batch_label(notes) when is_binary(notes) do
    case Regex.run(~r/\Aseries=(\S+) variant=(\S+)/, notes) do
      [_, name, variant] -> "#{name} · #{variant}"
      _ -> "not in a series"
    end
  end

  def batch_label(_notes), do: "not in a series"

  @doc """
  The summary of one series per variant, for the rpc console next to
  `TalesForge.Ops.Playtest.Series.progress/1`:

      bin/ex_tales_forge rpc 'TalesForge.Ops.Playtest.CharacterChanges.Summary.series_summary("jev-ab-1") |> IO.inspect()'
  """
  @spec series_summary(String.t()) :: %{String.t() => t()}
  def series_summary(name) when is_binary(name) do
    prefix = String.replace("series=#{name} variant=", ~w(\\ % _), &"\\#{&1}")

    from(r in PlaytestRun, where: like(r.notes, ^"#{prefix}%"))
    |> Repo.all()
    |> batches()
    |> Map.new(fn %{label: label, summary: s} ->
      {label |> String.split(" · ") |> List.last(), s}
    end)
  end

  defp median([]), do: nil

  defp median(values) do
    sorted = Enum.sort(values)
    n = length(sorted)
    mid = div(n, 2)

    if rem(n, 2) == 1,
      do: Enum.at(sorted, mid) / 1,
      else: (Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2
  end

  defp mean([]), do: nil
  defp mean(values), do: Enum.sum(values) / length(values)
end
