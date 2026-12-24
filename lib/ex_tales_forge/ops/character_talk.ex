defmodule TalesForge.Ops.CharacterTalk do
  @moduledoc """
  The character talk harness (#1218): talk directly to any character in any
  adventure and scene, without character creation, the prologue or travel.

  A run starts a temporary real game of the adventure
  (`TalesForge.Game.CharacterTalk.open/1`), sets up the scene on its
  chronicle (place, trust, items, witnesses, known, player name and sex),
  and plays each player line to the character through the real turn and the
  character voice call (`TalesForge.Game.CharacterVoice`). Each turn is
  stored in the chronicle talk record, so a later turn has the earlier talk.
  The temporary game is deleted when the run ends, also on an error.

  `mix character.talk` is the command line of this module.
  """

  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Ops.CharacterTalk.Trace

  @typedoc """
  A scene: `:adventure`, `:character`, and optionally `:place`, `:trust`,
  `:items`, `:witnesses`, `:known`, `:player_name`, `:player_sex` and
  `:turns` (the player lines of a scripted scene).
  """
  @type scene :: %{optional(atom()) => term()}

  @typedoc "One turn: the player line, the reply (nil on a dry run), the messages and the mind step."
  @type turn :: %{
          player: String.t(),
          reply: String.t() | nil,
          messages: [map()],
          mind_step: map() | nil
        }

  @typedoc """
  Run options: `:caller` (the LLM caller, nil for the configured adapter),
  `:dry_run`, `:show_prompt` and `:print` (gets each output text).
  """
  @type opts :: keyword()

  @scene_keys ~w(place trust items witnesses known player_name player_sex)

  @doc """
  Runs the scripted `scene` and returns the turns. The scene is a map
  with string or atom keys.
  """
  @spec run_scene(map(), opts()) :: {:ok, [turn()]} | {:error, String.t()}
  def run_scene(scene, opts \\ []) do
    scene = normalize(scene)

    with :ok <- require_keys(scene) do
      with_game(scene, fn id ->
        play_all(%{id: id, scene: scene, opts: opts}, scene[:turns] || [])
      end)
    end
  end

  @doc "Reads a JSON scene file and runs it (`run_scene/2`)."
  @spec run_file(Path.t(), opts()) :: {:ok, [turn()]} | {:error, String.t()}
  def run_file(path, opts \\ []) do
    with {:ok, scene} <- read_scene(path), do: run_scene(scene, opts)
  end

  @doc "Reads and checks a JSON scene file."
  @spec read_scene(Path.t()) :: {:ok, map()} | {:error, String.t()}
  def read_scene(path) do
    with {:ok, text} <- read(path), do: decode(path, text)
  end

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> {:ok, text}
      {:error, _reason} -> {:error, "missing scene file #{path}"}
    end
  end

  defp decode(path, text) do
    case Jason.decode(text) do
      {:ok, %{} = scene} ->
        {:ok, scene}

      {:ok, _other} ->
        {:error, "scene file #{path} is not a JSON object"}

      {:error, error} ->
        {:error, "scene file #{path} is not valid JSON: #{Exception.message(error)}"}
    end
  end

  @doc """
  Starts the scene and plays lines read with `read_line` (a function that
  returns the next line, or `:eof`) until `/quit` or the end of input.
  Returns the turns.
  """
  @spec repl(scene(), (-> String.t() | :eof), opts()) ::
          {:ok, [turn()]} | {:error, String.t()}
  def repl(scene, read_line, opts \\ []) do
    scene = normalize(scene)

    with :ok <- require_keys(scene) do
      with_game(scene, fn id ->
        loop(%{id: id, scene: scene, opts: opts, read_line: read_line}, [])
      end)
    end
  end

  # Opens the temporary game, sets up the scene, runs `fun`, and always
  # deletes the game.
  defp with_game(scene, fun) do
    case GameTalk.open(scene[:adventure]) do
      {:ok, id} ->
        try do
          with :ok <- GameTalk.setup(id, scene[:character], scene), do: fun.(id)
        after
          GameTalk.close(id)
        end

      {:error, message} ->
        {:error, message}
    end
  end

  defp play_all(run, turns) do
    turns
    |> Enum.reduce_while({:ok, []}, fn line, {:ok, done} ->
      case play(run, line) do
        {:ok, turn} -> {:cont, {:ok, [turn | done]}}
        {:error, message} -> {:halt, {:error, message}}
      end
    end)
    |> then(fn
      {:ok, done} -> {:ok, Enum.reverse(done)}
      error -> error
    end)
  end

  defp loop(run, done) do
    case run.read_line.() do
      :eof ->
        {:ok, Enum.reverse(done)}

      line ->
        case String.trim(line) do
          "/quit" -> {:ok, Enum.reverse(done)}
          "" -> loop(run, done)
          text -> repl_turn(run, text, done)
        end
    end
  end

  defp repl_turn(run, text, done) do
    case play(run, text) do
      {:ok, turn} ->
        unless run.opts[:dry_run] do
          print(run.opts, (turn.reply || "") <> "\n")
          print(run.opts, Trace.block(turn.mind_step))
        end

        loop(run, [turn | done])

      {:error, message} ->
        {:error, message}
    end
  end

  defp play(run, line) do
    opts = run.opts
    say_opts = [dry_run: opts[:dry_run] == true, caller: opts[:caller]]

    case GameTalk.say(
           %{game_id: run.id, slug: run.scene[:character], words: line},
           say_opts
         ) do
      {:ok, %{reply: reply, messages: messages, mind_step: mind_step}} ->
        turn = %{player: line, reply: reply, messages: messages, mind_step: mind_step}
        if opts[:show_prompt] || opts[:dry_run], do: print(opts, prompt_text(messages))
        if opts[:dry_run], do: print(opts, Trace.block(mind_step))
        {:ok, turn}

      {:error, message} ->
        {:error, message}
    end
  end

  @doc "One-block mind trace for a turn, or \"no mind step\" when none ran."
  @spec trace(map() | nil) :: String.t()
  defdelegate trace(mind_step), to: Trace, as: :format

  @doc "The assembled character voice prompt: the system message, then the user message."
  @spec prompt_text([map()]) :: String.t()
  def prompt_text(messages) do
    text =
      Enum.map_join(messages, "\n\n", fn m -> "=== #{m.role} ===\n#{m.content}" end)

    "\n" <> text <> "\n"
  end

  defp print(opts, text), do: (opts[:print] || (&IO.write/1)).(text)

  @doc """
  The Markdown text of a scripted `scene` and its `turns`.
  """
  @spec markdown(map(), [turn()]) :: String.t()
  def markdown(scene, turns) do
    scene = normalize(scene)

    head = [
      "# Character talk: #{scene[:character]}",
      "",
      "- Adventure: #{scene[:adventure]}",
      "- Character: #{scene[:character]}"
    ]

    details =
      for {label, key} <- [
            {"Place", :place},
            {"Trust", :trust},
            {"Items", :items},
            {"Witnesses", :witnesses},
            {"Player name", :player_name},
            {"Player sex", :player_sex}
          ],
          value = scene[key],
          value not in [nil, []],
          do: "- #{label}: #{show(value)}"

    known = if scene[:known], do: ["- Known: the character knows the player's name"], else: []

    blocks =
      turns
      |> Enum.with_index(1)
      |> Enum.flat_map(fn {turn, n} ->
        reply = if turn.reply in [nil, ""], do: "_(dry run: no reply)_", else: turn.reply

        [
          "",
          "## Turn #{n}",
          "",
          "**Player:** #{turn.player}",
          "",
          "**Reply:** #{reply}",
          "",
          Trace.markdown(turn[:mind_step])
        ]
      end)

    Enum.join(head ++ details ++ known ++ blocks, "\n") <> "\n"
  end

  defp show(list) when is_list(list), do: Enum.join(list, ", ")
  defp show(value), do: to_string(value)

  defp require_keys(scene) do
    cond do
      !is_binary(scene[:adventure]) -> {:error, "the scene needs an adventure"}
      !is_binary(scene[:character]) -> {:error, "the scene needs a character"}
      true -> :ok
    end
  end

  # String keys to atoms, and the `player` map to `player_name` and `player_sex`.
  defp normalize(scene) do
    scene
    |> Enum.map(fn {k, v} -> {key(k), v} end)
    |> Map.new()
    |> player()
    |> Map.update(:turns, nil, &List.wrap/1)
    |> drop_nil_turns()
  end

  defp drop_nil_turns(%{turns: nil} = scene), do: Map.delete(scene, :turns)
  defp drop_nil_turns(scene), do: scene

  defp key(k) when is_atom(k), do: k

  defp key(k) when is_binary(k) do
    if k in ["adventure", "character", "turns", "player" | @scene_keys],
      do: String.to_atom(k),
      else: k
  end

  defp player(%{player: %{} = player} = scene) do
    scene
    |> Map.put_new(:player_name, player["name"] || player[:name])
    |> Map.put_new(:player_sex, player["sex"] || player[:sex])
    |> Map.delete(:player)
  end

  defp player(%{player: name} = scene) when is_binary(name),
    do: scene |> Map.put_new(:player_name, name) |> Map.delete(:player)

  defp player(scene), do: scene
end
