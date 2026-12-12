defmodule TalesForgeWeb.AdminLive.TurnLive.Changes do
  @moduledoc """
  Admin turn view (A1b-UI, #829): the previous and next links and the diff of
  each section against the previous turn (`TalesForge.Ops.Admin.TurnDiff`).
  Read-only: links and text only.
  """

  use TalesForgeWeb, :html

  alias TalesForge.Ops.Admin
  alias TalesForge.Ops.Admin.{TurnDiff, TurnView}
  alias TalesForge.Ops.Admin.TurnDiff.Hunks

  @sections ~w(turn-player-text turn-jev-read turn-roll turn-what-moved turn-rules-fired
                turn-npc-purses turn-place turn-gm-prompt turn-gm-reply)

  attr :id, :string, required: true
  attr :key, :string, required: true
  attr :label, :string, required: true
  attr :to, :string, default: nil

  @doc "A patch link to a turn, or a disabled mark at the first or last turn."
  @spec step(map()) :: Phoenix.LiveView.Rendered.t()
  def step(assigns) do
    ~H"""
    <.link
      :if={@to}
      id={@id}
      patch={@to}
      data-turn-key={@key}
      class="rounded border border-[var(--paper-rule)] px-3 py-1.5 text-[var(--paper-accent)]"
    >
      {@label}
    </.link>
    <span
      :if={is_nil(@to)}
      id={@id}
      aria-disabled="true"
      class="rounded border border-[var(--paper-rule)] px-3 py-1.5 text-[var(--paper-muted)] opacity-50"
    >
      {@label}
    </span>
    """
  end

  @doc "The path of turn `n`, with `?view=full` when `full` is true."
  @spec turn_path(map(), pos_integer(), boolean()) :: String.t()
  def turn_path(session, n, false), do: ~p"/admin/play/sessions/#{session.id}/turns/#{n}"

  def turn_path(session, n, true),
    do: ~p"/admin/play/sessions/#{session.id}/turns/#{n}?view=full"

  # --- changes from the previous turn -------------------------------------------

  attr :diff, :any, default: nil
  attr :label, :string, required: true
  slot :inner_block, required: true

  @doc """
  The diff of a section, or its plain content with a note when the previous
  turn gives nothing to compare with. The diff shows only the hunks, like
  `git diff`. Each run of hidden equal lines is one `<details>` row that opens
  in place in the browser. A section with no change is one line.
  """
  @spec changes(map()) :: Phoenix.LiveView.Rendered.t()
  def changes(%{diff: {:diff, lines}} = assigns) do
    assigns = assign(assigns, :hunks, Hunks.build(lines))

    ~H"""
    <p :if={@hunks == :unchanged} data-diff-unchanged class="text-xs text-[var(--paper-muted)]">
      {@label}: unchanged
    </p>
    <div
      :if={@hunks != :unchanged}
      data-diff
      class="max-h-[70vh] overflow-auto rounded bg-[var(--paper-bg)] p-3 font-mono text-xs"
    >
      <%= for {kind, chunk} <- @hunks do %>
        <div :if={kind == :hunk} data-diff-hunk>
          <.diff_line :for={{op, text} <- chunk} op={op} text={text} />
        </div>
        <details :if={kind == :hidden} data-diff-hidden>
          <summary class="cursor-pointer text-[var(--paper-muted)]">
            … {length(chunk)} unchanged {if length(chunk) == 1, do: "line", else: "lines"}
          </summary>
          <.diff_line :for={{op, text} <- chunk} op={op} text={text} />
        </details>
      <% end %>
    </div>
    """
  end

  def changes(assigns) do
    assigns = assign(assigns, :note, note(assigns.diff))

    ~H"""
    <p :if={@note} data-diff-note class="text-xs text-[var(--paper-muted)]">{@note}</p>
    {render_slot(@inner_block)}
    """
  end

  attr :op, :atom, required: true
  attr :text, :string, required: true

  defp diff_line(assigns) do
    ~H"""
    <span data-diff-line={@op} class={["block whitespace-pre-wrap", line_class(@op)]}>{marker(@op)} {@text}</span>
    """
  end

  defp marker(:del), do: "−"
  defp marker(:ins), do: "+"
  defp marker(:eq), do: " "

  defp line_class(:del), do: "bg-[var(--paper-warn-bg)] text-[var(--paper-danger-ink)]"
  defp line_class(:ins), do: "bg-[var(--paper-ok-bg)] text-[var(--paper-ok-ink)]"
  defp line_class(:eq), do: nil

  defp note({:plain, :no_previous_turn}),
    do: "Changes: no previous turn, so this is the full content."

  defp note({:plain, :no_previous_data}),
    do: "Changes: the previous turn has no stored data here, so this is the full content."

  defp note(_diff), do: nil

  @doc """
  The diff of each section against the previous turn, keyed by section id.
  Empty when there is no turn or the full view is on.
  """
  @spec diffs(TurnView.t() | nil, TurnView.t() | nil, boolean()) :: %{String.t() => TurnDiff.t()}
  def diffs(nil, _previous, _full), do: %{}
  def diffs(_view, _previous, true), do: %{}

  def diffs(view, previous, false) do
    Map.new(@sections, fn id ->
      before = if previous, do: section_text(id, previous), else: :no_turn
      {id, TurnDiff.compare(before, section_text(id, view))}
    end)
  end

  # The text of a section that the diff compares. Structured data is pretty
  # JSON, one field per line. Nil means that the turn has no stored data.
  defp section_text("turn-player-text", view), do: view.turn.player_action
  defp section_text("turn-jev-read", view), do: json(view.intent)
  defp section_text("turn-roll", view), do: json(view.turn.mechanical_resolution)
  defp section_text("turn-what-moved", %{outcome: nil}), do: nil

  defp section_text("turn-what-moved", %{outcome: outcome}),
    do: tick_line(outcome) <> json(outcome.payload)

  defp section_text("turn-rules-fired", %{rules: []}), do: "No premise or prose finding."

  defp section_text("turn-rules-fired", %{rules: rules}) do
    Enum.map_join(rules, "\n", fn rule ->
      Enum.join([tick_line(rule) <> rule_label(rule.kind) | rule_lines(rule)], "\n")
    end)
  end

  defp section_text("turn-npc-purses", view), do: json(view.purses)
  defp section_text("turn-place", %{place: nil}), do: nil

  defp section_text("turn-place", %{place: place, present: present}) do
    Enum.join(
      ["Place: #{place.name} (#{place.id})" | Enum.map(present, &"Present: #{&1.name}")],
      "\n"
    )
  end

  defp section_text("turn-gm-prompt", view), do: prompt_text(view.gm_prompt)

  defp section_text("turn-gm-reply", %{turn: turn, gm_reply: reply}) do
    raw = reply && reply.payload["gm_reply"]
    "Narrative: #{turn.narrative}\n" <> tick_line(reply) <> (json(raw) || "No raw GM reply.")
  end

  defp tick_line(%{by_tick: true}), do: "(by tick) "
  defp tick_line(_tied), do: ""

  defp json(data) when data in [nil, %{}], do: nil
  defp json(data), do: Admin.encode_json(data)

  # --- section text helpers ----------------------------------------------------

  @doc "The heading of a premise or prose finding."
  @spec rule_label(String.t()) :: String.t()
  def rule_label("player.false_premise"), do: "Premise findings"
  def rule_label("turn.prose_mismatch"), do: "Prose findings"
  def rule_label(kind), do: kind

  @doc "The lines of a premise or prose finding."
  @spec rule_lines(map()) :: [String.t()]
  def rule_lines(%{kind: "player.false_premise", payload: payload}) do
    for c <- List.wrap(payload["claims"]) do
      "#{c["kind"]}: \"#{c["claim"]}\" → #{c["correction"]}"
    end
  end

  def rule_lines(%{kind: "turn.prose_mismatch", payload: payload}) do
    for m <- List.wrap(payload["mismatches"]), do: "#{m["kind"]}: #{m["detail"]}"
  end

  def rule_lines(%{payload: payload}), do: [Jason.encode!(payload)]

  @doc "The GM prompt messages as one text, or nil when none is stored."
  @spec prompt_text([map()] | nil) :: String.t() | nil
  def prompt_text(nil), do: nil

  def prompt_text(messages) do
    Enum.map_join(messages, "\n\n", fn
      %{"role" => role, "content" => content} -> "=== #{role} ===\n#{content}"
      other -> Jason.encode!(other, pretty: true)
    end)
  end
end
