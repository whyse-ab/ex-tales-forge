defmodule TalesForgeWeb.CreationSlip do
  @moduledoc """
  The slip of the creation conversation (docs/ui-suggestions/2026-12-03-
  character-creation): the seal, the name, the origin, one line of who the
  player is and, once the player adds them, the appearance and the personality;
  then, live, how they carry themselves and the six stats
  (`TalesForgeWeb.CreationSheet`). On a laptop it is a sheet beside the story. On a phone it is a
  44px strip above the quill (seal and name); a tap opens the sheet. The parent
  handles `phx-click="toggle_slip"`.
  """
  use TalesForgeWeb, :html

  alias TalesForge.CharacterCreation.Slip
  alias TalesForgeWeb.{CreationSheet, CreationSheetStats}

  attr :slip, Slip, required: true
  attr :open, :boolean, default: false
  attr :sheet, :map, default: nil, doc: "the live derived character, or nil"
  attr :thinking, :boolean, default: false
  attr :from, :string, default: nil, doc: "the stat picked to give a point, or nil"
  attr :note, :string, default: nil, doc: "why a tweak was dropped, or nil"
  attr :range, :any, default: {3, 18}, doc: "the range of a final stat"

  def slip(assigns) do
    ~H"""
    <aside id="creation-slip" class="ms-slip" data-open={to_string(@open)} aria-label="Your slip">
      <button
        type="button"
        id="creation-slip-strip"
        class="ms-slip-strip"
        phx-click="toggle_slip"
        aria-expanded={to_string(@open)}
        aria-controls="creation-slip-body"
      >
        <span class="ms-slip-seal" aria-hidden="true">{Slip.initials(@slip)}</span>
        <span class="ms-slip-title" data-unnamed={to_string(is_nil(@slip.name))}>
          {Slip.title(@slip)}
        </span>
        <span class="ms-slip-chevron" aria-hidden="true"></span>
      </button>
      <div id="creation-slip-body" class="ms-slip-body">
        <p class="play-label ms-slip-heading">The slip</p>
        <div class="ms-slip-seal ms-slip-seal-large" aria-hidden="true">{Slip.initials(@slip)}</div>
        <dl class="ms-slip-fields">
          <div>
            <dt class="play-label">Name</dt>
            <dd id="slip-name" data-empty={to_string(is_nil(@slip.name))}>{Slip.title(@slip)}</dd>
          </div>
          <div>
            <dt class="play-label">Origin</dt>
            <dd id="slip-origin" data-empty={to_string(is_nil(@slip.origin))}>
              {@slip.origin || "Not yet chosen"}
            </dd>
          </div>
          <div>
            <dt class="play-label">Who you are</dt>
            <dd id="slip-line" data-empty={to_string(is_nil(@slip.line))}>
              {@slip.line || "Not yet said"}
            </dd>
          </div>
          <div :for={{id, label, cue} <- cues(@slip)} :if={cue}>
            <dt class="play-label">{label}</dt>
            <dd id={id}>{cue}</dd>
          </div>
        </dl>
        <CreationSheet.carriage sheet={@sheet} thinking={@thinking} />
        <CreationSheetStats.stats
          sheet={@sheet}
          thinking={@thinking}
          from={@from}
          note={@note}
          range={@range}
        />
      </div>
    </aside>
    """
  end

  defp cues(slip) do
    [
      {"slip-appearance", "Appearance", slip.appearance},
      {"slip-personality", "Personality", slip.personality}
    ]
  end
end
