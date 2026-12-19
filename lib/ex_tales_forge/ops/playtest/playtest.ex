defmodule TalesForge.Ops.Playtest do
  @moduledoc """
  Owns: Persona bot runs, their scores and reports, and the focus group.

  Does not belong here: The offline intent evaluation (use Ops.Eval). Game rules or the turn flow (use Game). The AI call log (use AI).

  The public module of the Playtest sub-area of Ops (decision 0012). Other
  areas call this module, not the Playtest internals. Each function delegates
  at run time to the internal module that does the work. The functions are
  grouped by what callers need: runs, the run page, the Jev headline,
  personas, the commit and the focus group.

  The playtest admin pages call `TalesForge.Ops.Playtest.Summary`,
  `TalesForge.Ops.Playtest.CharacterChanges` and
  `TalesForge.Ops.Playtest.CharacterChanges.Summary` directly. These files and the
  pages are on the `[admin]` deploy lane (`.github/deploy-lanes.txt`). This
  module is not on that lane, so it does not call them.

  Types: the data that callers get back or pattern-match on.

    * `TalesForge.Ops.Playtest.CharacterChanges`: the character changes of
      one run.
    * `TalesForge.Ops.Playtest.CharacterChanges.Character`,
      `TalesForge.Ops.Playtest.CharacterChanges.Field` and
      `TalesForge.Ops.Playtest.CharacterChanges.Summary`: its parts and the
      batch summary.

  Names: the process names of the two task supervisors that the application
  starts, `TalesForge.Ops.Playtest.Supervisor` and
  `TalesForge.Ops.Playtest.SeriesSupervisor`. They are names, not modules.
  """

  alias TalesForge.Ops.Playtest.{
    FocusGroup,
    JevHeadline,
    Personas,
    Reports,
    RunMeta,
    Runner,
    Scorer
  }

  alias TalesForge.Ops.Playtest.FocusGroup.{Brief, Report}
  alias TalesForge.Schemas.PlaytestRun

  # Runs

  @doc "Starts a persona bot run (`TalesForge.Ops.Playtest.Runner.start/3`)."
  @spec start(String.t(), String.t(), keyword()) :: term()
  defdelegate start(persona_id, module, opts \\ []), to: Runner

  @doc "Waits until a run stops (`TalesForge.Ops.Playtest.Runner.await/3`)."
  @spec await(String.t(), non_neg_integer(), pos_integer()) :: term()
  defdelegate await(run_id, timeout_ms, poll_ms \\ 1_000), to: Runner

  @doc "The adventure modules a run can play (`TalesForge.Ops.Playtest.Runner.modules/0`)."
  @spec modules() :: [String.t()]
  defdelegate modules, to: Runner

  @doc "All runs, newest first (`TalesForge.Ops.Playtest.Reports.list_runs/0`)."
  @spec list_runs() :: [map()]
  defdelegate list_runs, to: Reports

  @doc "One run (`TalesForge.Ops.Playtest.Reports.get_run/1`)."
  @spec get_run(String.t()) :: {:ok, PlaytestRun.t()} | {:error, :not_found}
  defdelegate get_run(id), to: Reports

  @doc "Scores a finished run (`TalesForge.Ops.Playtest.Scorer.score/1`)."
  @spec score(String.t()) :: term()
  defdelegate score(run_id), to: Scorer

  # The run page

  @doc "The headline score of a run (`TalesForge.Ops.Playtest.Reports.latest_score/1`)."
  @spec latest_score(String.t()) :: term()
  defdelegate latest_score(run_id), to: Reports

  @doc "The Jev affect rows per turn (`TalesForge.Ops.Playtest.Reports.turn_affect_scores/1`)."
  @spec turn_affect_scores(String.t()) :: list()
  defdelegate turn_affect_scores(run_id), to: Reports

  @doc "The turns of a session in order (`TalesForge.Ops.Playtest.Reports.turn_records/1`)."
  @spec turn_records(String.t()) :: list()
  defdelegate turn_records(session_id), to: Reports

  @doc "The opening narration of a session (`TalesForge.Ops.Playtest.Reports.opening/1`)."
  @spec opening(String.t()) :: %{location_name: String.t(), narrative: String.t()} | nil
  defdelegate opening(session_id), to: Reports

  @doc "The call-type metrics of a session (`TalesForge.Ops.Playtest.Reports.metrics/1`)."
  @spec metrics(String.t()) :: term()
  defdelegate metrics(session_id), to: Reports

  # The Jev headline

  @doc """
  The Jev headline of turn rows, or nil for no rows
  (`TalesForge.Ops.Playtest.Reports.jev_headline/1`).
  """
  @spec jev_headline([JevHeadline.row()]) :: JevHeadline.t() | nil
  defdelegate jev_headline(turn_rows), to: Reports

  @doc "The headline as one line (`TalesForge.Ops.Playtest.JevHeadline.format/1`)."
  @spec format_headline(%{score: float() | nil, unsure_share: float() | nil}) :: String.t()
  defdelegate format_headline(headline), to: JevHeadline, as: :format

  @doc "The headline groups as one line (`TalesForge.Ops.Playtest.JevHeadline.breakdown/1`)."
  @spec headline_breakdown(%{
          high: integer(),
          low: integer(),
          middle: integer(),
          unsure: integer()
        }) ::
          String.t()
  defdelegate headline_breakdown(headline), to: JevHeadline, as: :breakdown

  @doc """
  The confidence from which a turn counts as confident
  (`TalesForge.Ops.Playtest.JevHeadline.unsure_below/0`).
  """
  @spec confident_from() :: float()
  defdelegate confident_from, to: JevHeadline, as: :unsure_below

  # Personas

  @doc "All personas (`TalesForge.Ops.Playtest.Personas.list/0`)."
  @spec personas() :: [map()]
  defdelegate personas, to: Personas, as: :list

  @doc "One persona by id (`TalesForge.Ops.Playtest.Personas.fetch/1`)."
  @spec persona(String.t()) :: {:ok, map()} | {:error, :unknown_persona}
  defdelegate persona(id), to: Personas, as: :fetch

  # The commit

  @doc "The git sha of the code that runs, or nil (`TalesForge.Ops.Playtest.RunMeta.git_sha/0`)."
  @spec git_sha() :: String.t() | nil
  defdelegate git_sha, to: RunMeta

  @doc "The first 7 characters of a sha (`TalesForge.Ops.Playtest.RunMeta.short_sha/1`)."
  @spec short_sha(String.t() | nil) :: String.t() | nil
  defdelegate short_sha(sha), to: RunMeta

  @doc "The GitHub link to a commit (`TalesForge.Ops.Playtest.RunMeta.commit_url/1`)."
  @spec commit_url(String.t() | nil) :: String.t() | nil
  defdelegate commit_url(sha), to: RunMeta

  # The focus group

  @doc "The focus group's persona ids (`TalesForge.Ops.Playtest.FocusGroup.persona_ids/0`)."
  @spec focus_group_personas() :: [String.t()]
  defdelegate focus_group_personas, to: FocusGroup, as: :persona_ids

  @doc "One persona's interview prompts (`TalesForge.Ops.Playtest.FocusGroup.prompts/1`)."
  @spec focus_group_prompts(map()) :: %{system: String.t(), user: String.t(), brief: String.t()}
  defdelegate focus_group_prompts(persona), to: FocusGroup, as: :prompts

  @doc "Runs the focus group (`TalesForge.Ops.Playtest.FocusGroup.run/1`)."
  @spec run_focus_group(keyword()) ::
          {:ok, [FocusGroup.interview()], [{String.t(), term()}]} | {:error, :disabled}
  defdelegate run_focus_group(opts), to: FocusGroup, as: :run

  @doc "The token count of a brief (`TalesForge.Ops.Playtest.FocusGroup.Brief.tokens/1`)."
  @spec focus_group_brief_tokens(String.t()) :: non_neg_integer()
  defdelegate focus_group_brief_tokens(brief), to: Brief, as: :tokens

  @doc "The token cap of a brief (`TalesForge.Ops.Playtest.FocusGroup.Brief.max_tokens/0`)."
  @spec focus_group_brief_cap() :: pos_integer()
  defdelegate focus_group_brief_cap, to: Brief, as: :max_tokens

  @doc "Today's report path (`TalesForge.Ops.Playtest.FocusGroup.Report.default_path/0`)."
  @spec focus_group_path() :: String.t()
  defdelegate focus_group_path, to: Report, as: :default_path

  @doc "The report as Markdown (`TalesForge.Ops.Playtest.FocusGroup.Report.markdown/3`)."
  @spec focus_group_markdown([FocusGroup.interview()], [{String.t(), term()}], keyword()) ::
          String.t()
  defdelegate focus_group_markdown(interviews, failures, opts), to: Report, as: :markdown

  @doc "A short digest of the report (`TalesForge.Ops.Playtest.FocusGroup.Report.digest/3`)."
  @spec focus_group_digest([FocusGroup.interview()], [{String.t(), term()}], String.t()) ::
          String.t()
  defdelegate focus_group_digest(interviews, failures, path), to: Report, as: :digest
end
