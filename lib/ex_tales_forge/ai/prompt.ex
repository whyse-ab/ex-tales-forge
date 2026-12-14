defmodule TalesForge.AI.Prompt.Ctx do
  @moduledoc """
  The input of a prompt (`TalesForge.AI.Prompt`):

    * `call` — the call type: `:gm`, `:scene` or `:intent`;
    * `role` — the app role (`TalesForge.Ops.Admin.AppRole`): `:production`,
      `:playtest` or `:local`;
    * `flags` — the feature flags that change the prompt (`read_flags/0`);
    * `data` — the call's data (for a GM turn, the GM context of
      `TalesForge.Game.Context.build_gm_context/1` plus the turn values).
  """

  defstruct call: :gm, role: :local, flags: %{}, data: %{}

  @type t :: %__MODULE__{
          call: :gm | :scene | :intent,
          role: atom(),
          flags: map(),
          data: map()
        }

  @doc "A context for a narration call (`:gm` or `:scene`) from a GM context."
  @spec from_gm_context(map(), :gm | :scene, keyword()) :: t()
  def from_gm_context(gm_context, call, opts \\ []) do
    %__MODULE__{
      call: call,
      role: Keyword.get_lazy(opts, :role, &TalesForge.Ops.Admin.AppRole.role/0),
      flags: Keyword.get_lazy(opts, :flags, &read_flags/0),
      data: Map.merge(gm_context, Map.new(Keyword.get(opts, :data, [])))
    }
  end

  @doc """
  The feature flags that change the prompt, read from `TalesForge.Ops.Config`.
  A turn reads them once, at its start.
  """
  @spec read_flags() :: %{atom() => boolean()}
  def read_flags do
    %{
      turn_outcome_in_prompt: TalesForge.Ops.Config.turn_outcome_in_prompt?(),
      npc_dialogue_memory: TalesForge.Ops.Config.npc_dialogue_memory?(),
      npc_first_meeting: TalesForge.Ops.Config.npc_first_meeting?(),
      npc_reactions: TalesForge.Ops.Config.npc_reactions?(),
      world_agents: TalesForge.Ops.Config.world_agents?(),
      skill_detail_level: TalesForge.Ops.Config.skill_detail_level?(),
      skill_split: TalesForge.Ops.Config.skill_split?()
    }
  end

  @doc "True when `flag` is on in `ctx`."
  @spec flag?(t(), atom()) :: boolean()
  def flag?(%__MODULE__{flags: flags}, flag), do: Map.get(flags, flag, false) == true
end

defmodule TalesForge.AI.Prompt do
  @moduledoc """
  A prompt as a composable pipeline of sections.

      ctx
      |> Prompt.new()
      |> Prompt.add_all(Profile.static_sections(ctx))
      |> Prompt.add_all(Profile.session_sections(ctx))
      |> Prompt.add_all(Profile.turn_sections(ctx))
      |> Prompt.to_messages()

  Each section (`TalesForge.AI.Prompt.Section`) has a slot: `:static`,
  `:session` or `:turn`. `to_messages/1` keeps the cache order
  static < session < turn, whatever the order of the `add` calls:

    * each `:static` section is one system message;
    * the `:session` sections are one user message;
    * the `:turn` sections are one user message, always last.

  A section that does not apply (`applies?/1`) or renders nil or `""` is left
  out. Sections in one user message are joined with `TalesForge.AI.Prompt.Section.separator/0`, unless the
  section sets its own glue (`TalesForge.AI.Prompt.Section.glue/1`).
  """

  alias TalesForge.AI.Prompt.Ctx
  alias TalesForge.AI.Prompt.Section

  defstruct ctx: nil, sections: []

  @type t :: %__MODULE__{ctx: Ctx.t(), sections: [module()]}
  @type message :: %{role: String.t(), content: String.t()}

  @slots [:static, :session, :turn]

  @doc "An empty prompt for `ctx`."
  @spec new(Ctx.t()) :: t()
  def new(%Ctx{} = ctx), do: %__MODULE__{ctx: ctx}

  @doc "Adds one section."
  @spec add(t(), module()) :: t()
  def add(%__MODULE__{} = prompt, section) when is_atom(section) do
    unless section.slot() in @slots,
      do: raise(ArgumentError, "#{inspect(section)}: slot must be one of #{inspect(@slots)}")

    %{prompt | sections: prompt.sections ++ [section]}
  end

  @doc "Adds sections in order."
  @spec add_all(t(), [module()]) :: t()
  def add_all(%__MODULE__{} = prompt, sections), do: Enum.reduce(sections, prompt, &add(&2, &1))

  @doc "The ids of the sections that apply, in cache order."
  @spec ids(t()) :: [atom()]
  def ids(%__MODULE__{} = prompt) do
    prompt |> ordered() |> Enum.filter(& &1.applies?(prompt.ctx)) |> Enum.map(& &1.id())
  end

  @doc "The text of one slot (the sections that apply, joined), or `\"\"`."
  @spec render_slot(t(), Section.slot()) :: String.t()
  def render_slot(%__MODULE__{ctx: ctx} = prompt, slot) do
    prompt.sections
    |> Enum.filter(&(&1.slot() == slot))
    |> rendered(ctx)
    |> join()
  end

  @doc "The messages in cache order: system messages, then session, then turn."
  @spec to_messages(t()) :: [message()]
  def to_messages(%__MODULE__{ctx: ctx} = prompt) do
    static =
      prompt.sections
      |> Enum.filter(&(&1.slot() == :static))
      |> rendered(ctx)
      |> Enum.map(fn {_section, text} -> %{role: "system", content: text} end)

    users =
      for slot <- [:session, :turn],
          Enum.any?(prompt.sections, &(&1.slot() == slot)),
          do: %{role: "user", content: render_slot(prompt, slot)}

    static ++ users
  end

  defp ordered(%__MODULE__{sections: sections}) do
    Enum.sort_by(sections, &Enum.find_index(@slots, fn s -> s == &1.slot() end))
  end

  defp rendered(sections, ctx) do
    sections
    |> Enum.filter(& &1.applies?(ctx))
    |> Enum.map(&{&1, &1.render(ctx)})
    |> Enum.reject(fn {_section, text} -> is_nil(text) or text == "" end)
  end

  defp join([]), do: ""

  defp join([{_first, text} | rest]) do
    Enum.reduce(rest, text, fn {section, next}, acc ->
      acc <> Section.glue(section) <> next
    end)
  end
end

defmodule TalesForge.AI.Prompt.Section do
  @moduledoc """
  One part of a prompt (`TalesForge.AI.Prompt`).

    * `id/0` — a stable atom, for tests and logs;
    * `slot/0` — `:static` (a system message), `:session` (stable for the
      session) or `:turn` (changes each turn);
    * `applies?/1` — false leaves the section out;
    * `render/1` — the text, or nil.

  The optional `glue/0` is the text before the section when it follows
  another section in the same message (default `separator/0`).
  """

  alias TalesForge.AI.Prompt.Ctx

  @type slot :: :static | :session | :turn

  @callback id() :: atom()
  @callback slot() :: slot()
  @callback applies?(Ctx.t()) :: boolean()
  @callback render(Ctx.t()) :: String.t() | nil
  @callback glue() :: String.t()
  @optional_callbacks glue: 0

  @separator "\n\n---\n\n"

  @doc "The separator between two sections of one user message."
  @spec separator() :: String.t()
  def separator, do: @separator

  @doc "The glue before `section`."
  @spec glue(module()) :: String.t()
  def glue(section) do
    if function_exported?(section, :glue, 0),
      do: section.glue(),
      else: @separator
  end

  @doc false
  defmacro __using__(opts) do
    id = Keyword.fetch!(opts, :id)
    slot = Keyword.fetch!(opts, :slot)

    quote do
      @behaviour TalesForge.AI.Prompt.Section

      @impl true
      def id, do: unquote(id)

      @impl true
      def slot, do: unquote(slot)

      @impl true
      def applies?(_ctx), do: true

      defoverridable applies?: 1
    end
  end
end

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

    alias TalesForge.Game.Structs.HandlerResult
    alias TalesForge.Game.Structs.MechanicalResolution
    alias TalesForge.Game.Structs.PlayerAction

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
