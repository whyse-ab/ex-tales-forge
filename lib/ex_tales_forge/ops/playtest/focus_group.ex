defmodule TalesForge.Ops.Playtest.FocusGroup do
  @moduledoc """
  Persona focus group: the playtest personas talk about the game and say what
  they want us to improve. A founder runs it after a playtest batch with
  `mix focus_group.run`. It is off by default (`FOCUS_GROUP_ENABLED=true`
  turns it on).

  For each of the five personas (Hawk, Paul, Lotta, Lars, and Ronny as the red
  team) the run does these steps:

  1. Elixir builds the questions (`FocusGroup.Questions`) and a capped brief
     (`FocusGroup.Brief`).
  2. One LLM call with purpose `persona_interview` returns the typed reply
     `%{answers: [%{q_id, text}], top_improvements: [], quit_risks: []}`.
  3. Elixir checks the reply, groups the improvements by product gap and
     writes the Markdown report (`FocusGroup.Report`).

  The persona text comes from `TalesForge.Ops.Playtest.Personas` only. This module
  adds no personality model of its own.

  The answers are synthetic. Read them as structured brainstorming next to real
  playtest and forum evidence, not as customer research.
  """

  alias TalesForge.AI.LLM
  alias TalesForge.Ops.Playtest.FocusGroup.{Brief, Questions}
  alias TalesForge.Ops.Playtest.Personas

  @persona_ids ~w(hawk paul lotta lars ronny)
  @red_team ~w(ronny)

  @typedoc "One persona's checked interview."
  @type interview :: %{
          persona: map(),
          red_team: boolean(),
          questions: [map()],
          answers: [%{q_id: String.t(), text: String.t()}],
          top_improvements: [String.t()],
          quit_risks: [String.t()],
          brief_tokens: non_neg_integer()
        }

  @doc "The persona ids in the focus group, in interview order."
  @spec persona_ids() :: [String.t()]
  def persona_ids, do: @persona_ids

  @doc "True for a red-team persona (Ronny)."
  @spec red_team?(String.t()) :: boolean()
  def red_team?(id), do: id in @red_team

  @doc """
  True when the focus group may run: `FOCUS_GROUP_ENABLED` is `"true"` or the
  app config `:focus_group_enabled` is `true`. The default is off.
  """
  @spec enabled?() :: boolean()
  def enabled? do
    Application.get_env(:ex_tales_forge, :focus_group_enabled, false) == true or
      System.get_env("FOCUS_GROUP_ENABLED") == "true"
  end

  @doc """
  Interviews the personas. Returns `{:ok, interviews, failures}`, where
  `failures` is a list of `{persona_id, reason}`.

  Options:
  - `:personas` - persona ids (default: all five).
  - `:llm` - a 3-arity function with the shape of `LLM.complete_persona_interview/3`
    (tests).
  - `:session_summary` - a fixed summary for every brief (tests and dry runs).
  """
  @spec run(keyword()) :: {:ok, [interview()], [{String.t(), term()}]} | {:error, :disabled}
  def run(opts \\ []) do
    if enabled?() do
      ids = Keyword.get(opts, :personas, @persona_ids)
      llm = Keyword.get(opts, :llm, &LLM.complete_persona_interview/3)

      {oks, errors} =
        ids
        |> Enum.map(fn id -> {id, interview(id, llm, opts)} end)
        |> Enum.split_with(fn {_id, result} -> match?({:ok, _}, result) end)

      {:ok, Enum.map(oks, fn {_id, {:ok, i}} -> i end),
       Enum.map(errors, fn {id, {:error, reason}} -> {id, reason} end)}
    else
      {:error, :disabled}
    end
  end

  @doc "The system and user prompt for one persona, with no AI call."
  @spec prompts(map(), keyword()) :: %{system: String.t(), user: String.t(), brief: String.t()}
  def prompts(persona, opts \\ []) do
    brief = Brief.build(persona, opts)
    questions = Questions.for_persona(persona)
    %{system: system_prompt(persona), user: user_prompt(questions, brief), brief: brief}
  end

  defp interview(id, llm, opts) do
    with {:ok, persona} <- Personas.fetch(id),
         %{system: system, user: user, brief: brief} = prompts(persona, opts),
         {:ok, reply} <- llm.(system, user, question_ids: Enum.map(Questions.bank(), & &1.id)),
         {:ok, typed} <- decode(reply, Questions.ids(persona)) do
      {:ok,
       Map.merge(typed, %{
         persona: persona,
         red_team: red_team?(id),
         questions: Questions.for_persona(persona),
         brief_tokens: Brief.tokens(brief)
       })}
    end
  end

  defp system_prompt(persona) do
    role =
      if red_team?(persona.id),
        do:
          "You are on the red team. Speak as the exploiter: name the limits you could bend and what would stop you.",
        else: "Speak as a player who wants the game to be good for you."

    """
    You are #{persona.name}, a player of Tales Forge, a text role-playing game run by an AI Game Master. You are in a focus group after a playtest. Answer in the first person, in #{persona.name}'s own voice. #{role}

    #{persona.notes}

    How to answer:
    - Answer every question by its id. Use two or three short sentences for each answer.
    - Name concrete moments from your last session when you can.
    - top_improvements: at most three changes, most important first.
    - quit_risks: at most two things that would make you quit.
    """
  end

  defp user_prompt(questions, brief) do
    """
    #{brief}
    Questions:
    #{Enum.map_join(questions, "\n", &"- #{&1.id}: #{&1.text}")}
    """
  end

  @doc """
  Checks a reply against the typed shape (call type: function). Answers with an
  unknown `q_id` or empty text are dropped. The reply needs at least one answer.
  Lists are cut to three improvements and two quit risks.
  """
  @spec decode(map(), [String.t()]) :: {:ok, map()} | {:error, term()}
  def decode(%{"answers" => answers} = reply, ids) when is_list(answers) do
    kept =
      for %{"q_id" => q, "text" => t} <- answers,
          q in ids,
          is_binary(t),
          String.trim(t) != "",
          do: %{q_id: q, text: String.trim(t)}

    case Enum.uniq_by(kept, & &1.q_id) do
      [] ->
        {:error, {:no_answers, reply}}

      kept ->
        {:ok,
         %{
           answers: Enum.sort_by(kept, &Enum.find_index(ids, fn id -> id == &1.q_id end)),
           top_improvements: strings(reply["top_improvements"], 3),
           quit_risks: strings(reply["quit_risks"], 2)
         }}
    end
  end

  def decode(reply, _ids), do: {:error, {:invalid_reply, reply}}

  defp strings(list, n) when is_list(list) do
    list
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.take(n)
  end

  defp strings(_other, _n), do: []

  @doc """
  Groups the improvements of all interviews by product gap (call type:
  function). An improvement goes to each gap with a keyword in its text, or to
  `"other"`. Returns `[{gap, [{persona_name, improvement}]}]`, the largest
  group first, with `"other"` last.
  """
  @spec themes([interview()]) :: [{map(), [{String.t(), String.t()}]}]
  def themes(interviews) do
    gaps = Brief.gaps()
    other = %{id: "other", title: "Other", keywords: [], text: ""}

    items =
      for i <- interviews, imp <- i.top_improvements do
        {i.persona.name, imp}
      end

    grouped =
      Enum.reduce(items, %{}, fn {_name, imp} = item, acc ->
        imp
        |> matching_gaps(gaps)
        |> case do
          [] -> [other]
          hits -> hits
        end
        |> Enum.reduce(acc, &Map.update(&2, &1, [item], fn list -> list ++ [item] end))
      end)

    grouped
    |> Enum.sort_by(fn {gap, list} -> {gap.id == "other", -length(list), gap.id} end)
  end

  defp matching_gaps(text, gaps) do
    words = text |> String.downcase() |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    Enum.filter(gaps, fn gap -> Enum.any?(gap.keywords, &keyword_hit?(&1, words)) end)
  end

  defp keyword_hit?(keyword, words) do
    Enum.any?(words, &String.starts_with?(&1, String.downcase(keyword)))
  end
end

defmodule TalesForge.Ops.Playtest.FocusGroup.Brief do
  @moduledoc """
  The interview brief for one persona (call type: function). It has two parts:

  1. The fixed product-gap list in `priv/playtest/focus_group/gaps.md`.
  2. A summary of the persona's last finished playtest run: module, turns,
     stop reason, the Jev session score and the last lines of the transcript.

  The brief has a hard token cap (`@max_tokens`). We estimate tokens as
  characters / 4. The gap list gets at most half of the cap. The session summary
  gets the rest. Text above the cap is cut.
  """

  import Ecto.Query

  alias TalesForge.Game
  alias TalesForge.Repo
  alias TalesForge.Schemas.{PlaytestRun, PlaytestScore}

  @max_tokens 1_200
  @chars_per_token 4
  @tail_lines 8
  @line_chars 240

  @doc "The hard token cap for one brief."
  @spec max_tokens() :: pos_integer()
  def max_tokens, do: @max_tokens

  @doc "Estimated tokens for a text (characters / 4, rounded up)."
  @spec tokens(String.t()) :: non_neg_integer()
  def tokens(text), do: div(String.length(text) + @chars_per_token - 1, @chars_per_token)

  @doc """
  The product gaps from `gaps.md`: `%{id, title, keywords, text}` in file order.
  """
  @spec gaps() :: [map()]
  def gaps do
    gaps_path()
    |> File.read!()
    |> String.split("\n")
    |> Enum.flat_map(&parse_gap/1)
  end

  defp gaps_path,
    do: Application.app_dir(:ex_tales_forge, "priv/playtest/focus_group/gaps.md")

  defp parse_gap("- " <> line) do
    case String.split(line, "|", parts: 4) |> Enum.map(&String.trim/1) do
      [id, title, keywords, text] ->
        [
          %{
            id: id,
            title: title,
            keywords: keywords |> String.split(",") |> Enum.map(&String.trim/1),
            text: text
          }
        ]

      _ ->
        []
    end
  end

  defp parse_gap(_line), do: []

  @doc """
  The brief for a persona, as one text under the token cap. `opts`:
  `:session_summary` replaces the summary from the database (tests and dry runs).
  """
  @spec build(map(), keyword()) :: String.t()
  def build(persona, opts \\ []) do
    half = div(@max_tokens, 2) * @chars_per_token
    gap_text = gaps() |> Enum.map_join("\n", &"- #{&1.title}: #{&1.text}") |> cap(half)

    rest = @max_tokens * @chars_per_token - String.length(gap_text)

    summary =
      opts
      |> Keyword.get_lazy(:session_summary, fn -> last_session_summary(persona.id) end)
      |> cap(rest - 200)

    """
    Known product gaps (from playtests and forum research):
    #{gap_text}

    Your last session:
    #{summary}
    """
    |> cap(@max_tokens * @chars_per_token)
  end

  @doc """
  A short summary of the persona's last finished run, or a fixed line when
  there is none. Built from the database only, with no AI call.
  """
  @spec last_session_summary(String.t()) :: String.t()
  def last_session_summary(persona_id) do
    run =
      PlaytestRun
      |> where([r], r.persona == ^persona_id and r.status == "finished")
      |> order_by([r], desc: r.finished_at, desc: r.inserted_at)
      |> limit(1)
      |> Repo.one()

    case run do
      nil -> "No finished playtest run was found for you. Answer from your persona notes."
      run -> summarize(run)
    end
  end

  defp summarize(run) do
    score =
      PlaytestScore
      |> where([s], s.playtest_run_id == ^run.id and s.kind == "session_affect")
      |> order_by([s], asc: s.inserted_at)
      |> limit(1)
      |> Repo.one()

    [
      "Module #{run.module}, #{run.turns_played} of #{run.turn_limit} turns, stopped by #{run.stop_reason || "the turn limit"}.",
      score && "Jev session score #{format_score(score.overall)} of 5.",
      score && score.rationale && "Score note: #{score.rationale}",
      "Last lines of the session:",
      tail(run.game_session_id)
    ]
    |> Enum.reject(&(&1 in [nil, false, ""]))
    |> Enum.join("\n")
  end

  defp format_score(nil), do: "?"
  defp format_score(n), do: :erlang.float_to_binary(n * 1.0, decimals: 2)

  defp tail(nil), do: ""

  defp tail(session_id) do
    session_id
    |> Game.get_session!()
    |> Repo.preload([:turns, :scenes])
    |> Game.transcript()
    |> Enum.take(-@tail_lines)
    |> Enum.map_join("\n", fn %{role: role, text: text} ->
      "[#{role}] #{text |> to_string() |> String.replace("\n", " ") |> cap(@line_chars)}"
    end)
  end

  @doc false
  @spec cap(String.t(), integer()) :: String.t()
  def cap(text, max) when max <= 0, do: String.slice(text, 0, 0)

  def cap(text, max) do
    if String.length(text) <= max,
      do: text,
      else: String.slice(text, 0, max - 1) <> "…"
  end
end

defmodule TalesForge.Ops.Playtest.FocusGroup.Report do
  @moduledoc """
  Writes the focus-group report as Markdown and the short digest for the idea
  board card (call type: function).
  """

  alias TalesForge.Ops.Playtest.FocusGroup

  @doc "The default report path: `docs/research/focus-group-<date>.md`."
  @spec default_path(Date.t()) :: String.t()
  def default_path(date \\ Date.utc_today()),
    do: Path.join(["docs", "research", "focus-group-#{Date.to_iso8601(date)}.md"])

  @doc "The full Markdown report."
  @spec markdown([FocusGroup.interview()], [{String.t(), term()}], keyword()) :: String.t()
  def markdown(interviews, failures, opts \\ []) do
    date = Keyword.get(opts, :date, Date.utc_today())
    model = Keyword.get(opts, :model, "unknown")

    [
      "# Persona focus group, #{Date.to_iso8601(date)}\n",
      "Made by `mix focus_group.run` (model `#{model}`). The answers are synthetic: the playtest personas speak in character. Read them as structured brainstorming next to real playtest and forum evidence. Ronny is the red team.\n",
      "## Themes\n",
      themes_section(FocusGroup.themes(interviews)),
      "## Quit risks\n",
      quit_section(interviews),
      Enum.map(interviews, &persona_section/1),
      failures_section(failures)
    ]
    |> IO.iodata_to_binary()
  end

  defp themes_section([]), do: "No improvements came back.\n\n"

  defp themes_section(themes) do
    Enum.map(themes, fn {gap, items} ->
      [
        "### #{gap.title} (#{length(items)})\n\n",
        Enum.map(items, fn {name, imp} -> "- **#{name}:** #{imp}\n" end),
        "\n"
      ]
    end)
  end

  defp quit_section(interviews) do
    lines = for i <- interviews, risk <- i.quit_risks, do: "- **#{label(i)}:** #{risk}\n"
    if lines == [], do: "None came back.\n\n", else: [lines, "\n"]
  end

  defp persona_section(i) do
    by_id = Map.new(i.questions, &{&1.id, &1.text})

    [
      "## #{label(i)}\n\n",
      "Brief: about #{i.brief_tokens} tokens.\n\n",
      Enum.map(i.answers, fn a -> "**#{by_id[a.q_id]}**\n\n#{a.text}\n\n" end)
    ]
  end

  defp failures_section([]), do: []

  defp failures_section(failures) do
    [
      "## Interviews without a reply\n\n",
      Enum.map(failures, fn {id, reason} -> "- #{id}: `#{inspect(reason, limit: 5)}`\n" end)
    ]
  end

  defp label(%{persona: p, red_team: true}), do: "#{p.name} (red team)"
  defp label(%{persona: p}), do: p.name

  @doc "The short digest for the board card: counts, the top three themes, the report path."
  @spec digest([FocusGroup.interview()], [{String.t(), term()}], String.t()) :: String.t()
  def digest(interviews, failures, path) do
    top =
      interviews
      |> FocusGroup.themes()
      |> Enum.reject(fn {gap, _} -> gap.id == "other" end)
      |> Enum.take(3)
      |> Enum.map_join("; ", fn {gap, items} -> "#{gap.title} (#{length(items)})" end)

    [
      "Focus group: #{length(interviews)} of #{length(interviews) + length(failures)} personas answered.",
      top != "" && "Top themes: #{top}.",
      "Report: #{path}"
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join(" ")
  end
end
