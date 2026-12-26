defmodule TalesForge.Game.CharacterVoicePostureTest do
  @moduledoc """
  #1224 / #1231 (decision 0116): Aldo's four postures in their scenes,
  strategy obedience at the tail, prompt-caching byte-identical prefix,
  persisted posture/strategy in characters.runtime, and secret privacy.
  """
  # async: false - the character talk harness runs real turns with the LLM stubbed by dry run
  use TalesForge.DataCase, async: false

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForge.Characters.Memory.Relationships
  alias TalesForge.Characters.Mind
  alias TalesForge.Characters.People
  alias TalesForge.Characters.Roster.Seen
  alias TalesForge.Game.CharacterTalk, as: GameTalk
  alias TalesForge.Game.Sessions
  alias TalesForge.Ops.CharacterTalk
  alias TalesForgeWeb.PlayCharacterView
  alias TalesForgeWeb.PlayLive.CharacterView

  @private_scene "priv/evals/scenes/aldo_confronted_privately.json"
  @public_scene "priv/evals/scenes/aldo_exposed_publicly.json"

  defp load_scene(path, overrides \\ %{}) do
    base =
      Path.join(File.cwd!(), path)
      |> File.read!()
      |> Jason.decode!()
      |> Map.new(fn {k, v} -> {String.to_atom(k), v} end)

    Map.merge(base, overrides)
  end

  defp run_one(scene) do
    {:ok, [turn | _]} =
      CharacterTalk.run_scene(Map.put(scene, :turns, [hd(scene.turns)]),
        dry_run: true,
        print: fn _ -> :ok end
      )

    [%{content: _system}, %{content: user}] = turn.messages
    user
  end

  defp split_prompt(user) do
    [prefix_part, tail_and_turn] = String.split(user, "\n\n## Your mind right now\n", parts: 2)
    [tail_part, this_turn] = String.split(tail_and_turn, "\n\n## This turn\n", parts: 2)
    "## You\n" <> json = prefix_part |> String.split("\n\n") |> hd()

    %{
      sheet_raw: "## You\n" <> json,
      sheet: Jason.decode!(json),
      prefix: prefix_part,
      tail: tail_part,
      this_turn: this_turn
    }
  end

  describe "Aldo's four postures in their scenes (rescaled thresholds)" do
    test "aldo_confronted_privately.json (trust 0) picks guarded posture and deny strategy at the tail" do
      user = @private_scene |> load_scene() |> run_one()
      %{tail: tail} = split_prompt(user)

      assert tail =~ "Posture: confronted_privately_guarded"
      assert tail =~ "Maslow: safety"
      assert tail =~ "Stance: Aldo holds a tight cover"
      assert tail =~ "Strategy: deny"
    end

    test "aldo_confronted_privately.json (trusted variant, trust 0.5) picks bargain posture and bargain strategy at the tail" do
      user = @private_scene |> load_scene(%{trust: 0.5}) |> run_one()
      %{tail: tail} = split_prompt(user)

      assert tail =~ "Posture: confronted_privately_trusted"
      assert tail =~ "Maslow: safety"
      assert tail =~ "Stance: Aldo bargains quietly"
      assert tail =~ "Strategy: bargain"
    end

    test "aldo_exposed_publicly.json (trust 0) picks cornered posture and deflect strategy at the tail" do
      user = @public_scene |> load_scene() |> run_one()
      %{tail: tail} = split_prompt(user)

      assert tail =~ "Posture: exposed_publicly_cornered"
      assert tail =~ "Maslow: safety"
      assert tail =~ "Stance: Aldo deflects the accusation sharply and looks for a way out."
      assert tail =~ "Strategy: deflect"
    end

    test "aldo_exposed_publicly.json (trusted variant, trust 0.85) picks confess posture and confess strategy at the tail" do
      user = @public_scene |> load_scene(%{trust: 0.85}) |> run_one()
      %{tail: tail} = split_prompt(user)

      assert tail =~ "Posture: exposed_publicly_trusted"
      assert tail =~ "Maslow: belonging"
      assert tail =~ "Stance: Aldo stops denying, confesses"
      assert tail =~ "Strategy: confess"
    end

    test "with no tunnel evidence Aldo keeps his default posture" do
      scene = load_scene(@private_scene, %{items: [], witnesses: [], trust: 0.0})
      %{tail: tail} = scene |> run_one() |> split_prompt()

      assert tail =~ "Posture: default"
      assert tail =~ "Maslow: esteem"
      assert tail =~ "Strategy: test"
    end
  end

  describe "posture and strategy persistence across reload" do
    test "after a pressure turn, reloading the game reads the same posture and strategy from characters.runtime" do
      {:ok, game_id} = GameTalk.open("tin_valley")
      on_exit(fn -> GameTalk.close(game_id) end)

      :ok =
        GameTalk.setup(game_id, "aldo_of_brennick", %{
          place: "valley_inn",
          trust: 0.0,
          items: ["wagon_pin", "water_gate_pin"],
          witnesses: ["marit_harrow"],
          known: true
        })

      {:ok, %{messages: [_, %{content: user}]}} =
        GameTalk.say(
          %{
            game_id: game_id,
            slug: "aldo_of_brennick",
            words: "Aldo, I found these pins near the old mine tunnel."
          },
          dry_run: true
        )

      %{tail: tail} = split_prompt(user)
      assert tail =~ "Posture: exposed_publicly_cornered"
      assert tail =~ "Strategy: deflect"

      # Reload character row from DB and verify persisted runtime, mood, and trust.
      reloaded = People.get(game_id, "aldo_of_brennick")
      trust = Relationships.score(reloaded.row.id, Relationships.player_id(game_id))

      assert reloaded.row.runtime["posture"] == "exposed_publicly_cornered"
      assert reloaded.row.runtime["strategy"] == "deflect"
      assert is_integer(reloaded.row.runtime["mind_turn"])
      assert reloaded.row.mood in Mind.moods()
      assert trust < 0.0
    end
  end

  describe "prompt caching" do
    test "backstory, secret and tells are in the prefix; mood, trust, posture and strategy are at the tail; changing mood or posture leaves the prefix byte-identical" do
      {:ok, game_id} = GameTalk.open("tin_valley")
      on_exit(fn -> GameTalk.close(game_id) end)

      :ok =
        GameTalk.setup(game_id, "aldo_of_brennick", %{
          place: "valley_inn",
          trust: 0.4,
          items: ["wagon_pin", "water_gate_pin"],
          witnesses: [],
          known: true
        })

      {:ok, %{messages: [_, %{content: user1}]}} =
        GameTalk.say(
          %{game_id: game_id, slug: "aldo_of_brennick", words: "Tell me about these pins."},
          dry_run: true
        )

      p1 = split_prompt(user1)

      # Backstory, Secret, Tells, and When pressed are in the static prefix.
      assert is_binary(p1.sheet["backstory"]) and p1.sheet["backstory"] =~ "burned a village"
      assert is_binary(p1.sheet["secret"]) and p1.sheet["secret"] =~ "Guild"
      assert is_binary(p1.sheet["tells"]) and p1.sheet["tells"] =~ "thumb"
      assert is_binary(p1.sheet["when_pressed"]) and p1.sheet["when_pressed"] =~ "cover"

      # Mood, trust/relationship, posture, stance and strategy are absent from the prefix.
      for key <- ~w(mood relationship trust posture stance strategy) do
        refute Map.has_key?(p1.sheet, key)
      end

      # Dynamic state is at the tail right before ## This turn.
      assert p1.tail =~ "Mood:"
      assert p1.tail =~ "Trust toward speaker:"
      assert p1.tail =~ "Posture: confronted_privately_guarded"
      assert p1.tail =~ "Strategy: deny"

      # Change mood and trust (so posture switches to confronted_privately_trusted / bargain).
      {:ok, _} = Relationships.put(game_id, "aldo_of_brennick", 0.7)
      aldo = People.get(game_id, "aldo_of_brennick")
      People.update!(aldo, Map.put(aldo.runtime_state, "mood", "warm"))

      {:ok, %{messages: [_, %{content: user2}]}} =
        GameTalk.say(
          %{game_id: game_id, slug: "aldo_of_brennick", words: "We can keep this between us."},
          dry_run: true
        )

      p2 = split_prompt(user2)
      assert p2.tail =~ "Posture: confronted_privately_trusted"
      assert p2.tail =~ "Strategy: bargain"

      # The static ## You prefix is byte-identical across the mood & posture change!
      assert p2.sheet_raw == p1.sheet_raw
    end
  end

  describe "secret privacy" do
    test "Aldo's Secret, Tells and When pressed never appear in Roster.Seen or player-facing CharacterView" do
      {:ok, session} = Sessions.create_session(%{adventure_id: "tin_valley"})
      aldo = People.get(session.id, "aldo_of_brennick")

      secret = aldo.personality["secret"]
      tells = aldo.personality["tells"]
      assert is_binary(secret) and secret =~ "Guild"
      assert is_binary(tells) and tells =~ "thumb"

      # 1. GM's Roster.Seen view of present people
      seen_json = [aldo] |> Seen.blocks(%{}, nil) |> Jason.encode!()
      refute seen_json =~ secret
      refute seen_json =~ tells
      refute seen_json =~ "Guild"
      refute seen_json =~ "when_pressed"

      # 2. Player-facing CharacterView / PlayCharacterView
      character = %{
        id: "aldo_of_brennick",
        name: aldo.personality["name"],
        role: aldo.personality["role"],
        portrait_url: nil,
        known?: true
      }

      assigns =
        CharacterView.put(
          %{
            __changed__: %{},
            present_npcs: [character],
            cast: TalesForge.Characters.cast(session.id),
            strangers: %{},
            memories: [],
            dossier: "aldo_of_brennick"
          },
          session.world_state
        )

      html =
        render_component(&PlayCharacterView.character_view/1,
          character: assigns.dossier_character,
          memories: []
        )

      refute html =~ secret
      refute html =~ tells
      refute html =~ "Guild"
      refute html =~ "when_pressed"
    end
  end
end
