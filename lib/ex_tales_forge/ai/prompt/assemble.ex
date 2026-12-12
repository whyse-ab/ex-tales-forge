defmodule TalesForge.AI.Prompt.Files do
  @moduledoc """
  Prompt files of the narration calls (scene and GM turn) and the order
  `TalesForge.AI.Prompt.Assemble` puts them in.

  Message order is fixed so xAI's prompt cache can reuse the longest prefix:

  1. system: `narrator_system.txt` — shared table voice, identical for every call
  2. system: the adventure's rules — identical for the scene call and every GM turn
  3. system: the task (`scene_system.txt` or `gm_system.txt`)
  4. user: session-stable content (character sheet, adventure, opening scene)
  5. user: per-turn state (facts, location, inventory, NPCs, recent turns, and
     for a GM turn the server resolution, the validated PlayerAction and handler)

  1–2 are byte-identical between the scene call and the GM calls, so with the
  same `x-grok-conv-id` the opening scene warms the cache for GM turn 1. Nothing
  in 1–4 may change per turn; `test/ex_tales_forge/game/prompt_prefix_test.exs`
  guards this.
  """

  alias TalesForge.AI.Prompt.Ctx

  @doc "System prompt of the intent step (`priv/prompts/intent_system.txt`)."
  @spec intent_system() :: String.t()
  def intent_system, do: read_prompt("intent_system.txt")

  @doc "Shared table voice, message 1 of every narration call (`narrator_system.txt`)."
  @spec narrator_system() :: String.t()
  def narrator_system, do: read_prompt("narrator_system.txt")

  @doc """
  Task prompt of a GM turn, message 3, for an app role. The
  prompt is the fragments in `priv/prompts/gm_system/` that
  `gm_task_fragments/1` lists for the role.
  """
  @spec gm_system(atom()) :: String.t()
  def gm_system(role \\ :local) do
    %Ctx{call: :gm, role: role}
    |> gm_task_fragments()
    |> Enum.map_join(&read_prompt("gm_system/#{&1}.txt"))
  end

  @doc """
  The fragments of the GM task prompt (`priv/prompts/gm_system/`) for the app
  role. Production has a lean reply with no `location_name`, so its prompt
  leaves out the fragment that asks for it.

      iex> TalesForge.AI.Prompt.Files.gm_task_fragments(%TalesForge.AI.Prompt.Ctx{role: :production})
      ~w(head output)
      iex> TalesForge.AI.Prompt.Files.gm_task_fragments(%TalesForge.AI.Prompt.Ctx{role: :playtest})
      ~w(head location_name output)
  """
  @spec gm_task_fragments(Ctx.t()) :: [String.t()]
  def gm_task_fragments(%Ctx{role: :production}), do: ~w(head output)
  def gm_task_fragments(%Ctx{}), do: ~w(head location_name output)

  @doc "Task prompt of the opening/arrival scene, message 3 (`scene_system.txt`)."
  @spec scene_system() :: String.t()
  def scene_system, do: read_prompt("scene_system.txt")

  defmodule GmTurn do
    @moduledoc """
    What a GM turn adds to the context in
    `TalesForge.AI.Prompt.Assemble.gm_messages/3`: the server's mechanical
    resolution, the validated PlayerAction, the handler and the turn number.
    """

    alias TalesForge.Game.Schemas.{HandlerResult, MechanicalResolution, PlayerAction}

    @enforce_keys [:mechanical, :player_action, :handler, :turn_number]
    defstruct @enforce_keys

    @type t :: %__MODULE__{
            mechanical: MechanicalResolution.t() | nil,
            player_action: PlayerAction.t(),
            handler: HandlerResult.t(),
            turn_number: integer()
          }
  end

  @doc """
  Load the global rules in `priv/rules` (used by adventures without their own rules folder).
  """
  @spec load_rules() :: String.t()
  def load_rules do
    load_rules_from_dir(priv_path("rules"))
  end

  @doc """
  Load rules for a specific adventure, if it has its own pack in priv/adventures/<adventure_id>/rules.

  Falls back to global rules if no pack-specific rules/ directory is found.
  This is the key to making fully self-contained game packs (e.g. "Drakar och Demoner")
  actually drive the GM prompts.
  """
  @spec load_rules(String.t() | nil) :: String.t()
  def load_rules(adventure_id) when is_binary(adventure_id) do
    pack_rules_dir = Path.join([priv_path("adventures"), adventure_id, "rules"])

    if File.dir?(pack_rules_dir) and has_markdown?(pack_rules_dir) do
      load_rules_from_dir(pack_rules_dir)
    else
      load_rules_from_dir(priv_path("rules"))
    end
  end

  def load_rules(_other), do: load_rules_from_dir(priv_path("rules"))

  @doc """
  Load rules from an explicit directory (used by the Importer and for pack-aware sessions).
  Walks recursively and concatenates all .md files, sorted by path.
  """
  @spec load_rules_from_dir(String.t()) :: String.t()
  def load_rules_from_dir(dir) when is_binary(dir) do
    Path.wildcard(Path.join(dir, "**/*.md"))
    |> Enum.sort()
    |> Enum.map_join("\n\n---\n\n", fn path ->
      "### #{Path.relative_to(path, dir)}\n\n#{File.read!(path)}"
    end)
  end

  defp has_markdown?(dir) do
    Path.wildcard(Path.join(dir, "**/*.md")) != []
  end

  defp read_prompt(name), do: File.read!(priv_path("prompts/#{name}"))

  # Resolved at runtime: in a release priv lives under /app/lib/ex_tales_forge-<vsn>/priv,
  # not under the _build path a compile-time module attribute would capture.
  defp priv_path(rel), do: Path.join(:code.priv_dir(:ex_tales_forge), rel)
end

defmodule TalesForge.AI.Prompt.Assemble do
  @moduledoc """
  Puts a narration call together: the sections `TalesForge.AI.Prompt.Profile`
  lists for the call, rendered by `TalesForge.AI.Prompt` into messages (or, for
  tests and debugging, one flat string).

  The message order and the prompt-cache rules are in
  `TalesForge.AI.Prompt.Files`; the context comes from
  `TalesForge.Game.Context`. Neither calls back here.
  """

  alias TalesForge.AI.Prompt
  alias TalesForge.AI.Prompt.{Ctx, Profile}
  alias TalesForge.AI.Prompt.Files.GmTurn
  alias TalesForge.Game.Context
  alias TalesForge.Game.Schemas.{HandlerResult, PlayerAction}

  @doc "Messages for the opening/arrival scene call."
  @spec scene_messages(map()) :: [%{role: String.t(), content: String.t()}]
  def scene_messages(gm_context), do: messages(gm_context, :scene, data: [])

  @doc """
  Messages for a GM turn. Per-turn content, including the action, goes last.
  `opts[:role]` picks the app role (default `TalesForge.AppRole.role/1`).
  """
  @spec gm_messages(map(), GmTurn.t(), keyword()) :: [%{role: String.t(), content: String.t()}]
  def gm_messages(
        gm_context,
        %GmTurn{player_action: %PlayerAction{}, handler: %HandlerResult{}} = turn,
        opts \\ []
      ) do
    messages(gm_context, :gm, Keyword.put(opts, :data, Map.from_struct(turn)))
  end

  # `opts`: `:role` (default `TalesForge.AppRole.role/0`), `:flags` and the
  # call's `:data`.
  defp messages(gm_context, call, opts) do
    ctx = Ctx.from_gm_context(gm_context, call, opts)

    ctx
    |> Prompt.new()
    |> Prompt.add_all(Profile.sections(ctx))
    |> Prompt.to_messages()
  end

  @doc "The whole scene context of a session as one flat string (for tests and debugging)."
  @spec build_scene_user(TalesForge.Schemas.GameSession.t()) :: String.t()
  def build_scene_user(%TalesForge.Schemas.GameSession{} = session) do
    session |> Context.build_gm_context() |> format_gm_prompt()
  end

  @doc """
  The whole GM/scene context as one flat string: rules, then session-stable
  content, then per-turn state. The LLM receives the same sections as separate
  messages (see `gm_messages/3`); this flat view is for
  tests and debugging.
  """
  @spec format_gm_prompt(map()) :: String.t()
  def format_gm_prompt(context) do
    [context.rules, session_stable_section(context), per_turn_section(context)]
    |> join_sections()
  end

  @doc """
  Content that stays the same for the whole session (until the opening scene is
  replaced): the character's fixed sheet, the adventure, and the opening scene
  the player has already heard. Never put per-turn values (coins, wounds,
  inventory, turn numbers, clocks, NPC moods) here: it sits before the per-turn
  state so the prompt cache can reuse it on every turn.
  """
  @spec session_stable_section(map()) :: String.t()
  def session_stable_section(context), do: slot_text(context, :session)

  @doc "Everything that can change from turn to turn. Always last in the prompt."
  @spec per_turn_section(map()) :: String.t()
  def per_turn_section(context), do: slot_text(context, :turn)

  # The scene profile: the per-turn state with no GM turn tail.
  defp slot_text(context, slot) do
    ctx = Ctx.from_gm_context(context, :scene)

    ctx
    |> Prompt.new()
    |> Prompt.add_all(Profile.sections(ctx))
    |> Prompt.render_slot(slot)
  end

  defp join_sections(sections) do
    sections
    |> Enum.reject(&(is_nil(&1) or &1 == ""))
    |> Enum.join("\n\n---\n\n")
  end
end
