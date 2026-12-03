defmodule TalesForgeWeb.CreationFlowTest do
  @moduledoc """
  The whole new creation flow at `/new/:adventure`, with the canned stub GM
  (config `:creation_gm_adapter` in test): prologue, conversation, slip,
  "Begin the tale", and the game opens. No model is called.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Conversation
  alias TalesForge.CharacterCreation.Draft
  alias TalesForge.CharacterDrafts
  alias TalesForge.CharacterDrafts.StoredDraft
  alias TalesForge.CreationGmStub
  alias TalesForge.GameSessions
  alias TalesForge.Repo
  alias TalesForge.Schemas.{GameCharacter, GameSession}

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp say(view, text) do
    view |> form("#creation-form", %{"line" => text}) |> render_submit()
    render_async(view)
  end

  defp begin_tale(view) do
    view |> element("#creation-begin") |> render_click()
    {path, _flash} = assert_redirect(view)
    path
  end

  test "prologue, then the conversation, a proposal fills the slip, Begin creates a legal character, play opens",
       %{conn: conn} do
    # 1. The prologue comes first; the quill is not there yet.
    {:ok, view, html} = live(conn, "/new/tin_valley")
    assert html =~ "This is a tale of tin country"
    assert has_element?(view, "#creation-prologue button", "Turn the page")
    refute has_element?(view, "#creation-form")

    # 2. Turn the page: the GM's fixed opening line, an unfilled slip.
    view |> element("#creation-prologue button") |> render_click()
    assert has_element?(view, ~s([data-ms-role="gm"]), "Here begins a tale. Who will you be?")
    assert has_element?(view, "#slip-name", "Not yet named")
    refute has_element?(view, "#creation-begin")

    # 3. The stub asks one question; then the agreed proposal fills the slip.
    say(view, "I am Senn, a dwarf who was a miner.")
    assert has_element?(view, ~s([data-ms-role="gm"]), "What name are you known by")
    refute has_element?(view, "#creation-begin")

    say(view, "A hard hand off the west road.")
    assert has_element?(view, "#slip-name", "Senn")
    assert has_element?(view, "#slip-origin", "Miner")
    assert has_element?(view, "#creation-agreed", "Senn came in from the road")

    # 4. Begin the tale: a session, a legal character, the draft gone, the game opens.
    path = begin_tale(view)
    assert "/play/" <> id = path
    refute CharacterDrafts.latest("tf-tester", "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 0

    session = GameSessions.get_session!(id)
    assert session.name == "Tin Valley · Senn"
    assert session.world_state["adventure_id"] == "tin_valley"
    sheet = session.world_state["character"]
    assert sheet["name"] == "Senn" and sheet["race"] == "dwarf"

    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert character.name == "Senn" and character.race == "dwarf"
    assert character.definition["creation"]["occupation"] == "miner"

    # Legal by the old rules (the oracle), stats in range, five skills or more.
    creation = character.definition["creation"]

    draft = %Draft{
      adventure_id: "tin_valley",
      seed_key: creation["seed_key"],
      name: character.name,
      race: character.race,
      class: character.class,
      occupation: creation["occupation"],
      base_stats: creation["base_stats"],
      race_picks: creation["race_picks"],
      skills: creation["skill_choices"]
    }

    assert CC.validate(draft) == :ok
    assert map_size(character.skills) >= 5
    assert character.ocean != nil

    # The agreed tale, the slip and the talk are kept with the character.
    assert character.definition["backstory"] =~ "Senn came in from the road"
    assert character.definition["slip"]["name"] == "Senn"
    assert [%{"role" => "gm"} | _] = character.definition["transcript"]
    assert Enum.any?(character.definition["transcript"], &(&1["role"] == "player"))

    # 5. Play opens, with the new character.
    {:ok, play, html} = live(conn, path)
    assert html =~ "Senn"

    # ... and a turn plays on the new character (the mock GM runs inline).
    play |> form("#action-form", %{message: "I look around the inn."}) |> render_submit()
    render(play)
    assert has_element?(play, "[id$='-player']", "I look around the inn.")
  end

  test "Begin is a Derive result: a scripted GM's ids, not the old draft steps", %{conn: conn} do
    CreationGmStub.install([
      CreationGmStub.accept(%{"people" => "elf", "class" => "ranger", "origin" => "hunter"})
    ])

    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "An elven hunter, Senn.")

    "/play/" <> id = begin_tale(view)
    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert {character.race, character.class} == {"elf", "ranger"}
    assert character.definition["creation"]["model"] == "point_buy"
    assert length(character.definition["creation"]["race_picks"]) == 1
  end

  test "Begin is not offered before the GM agrees, and a forged event does nothing", %{conn: conn} do
    CreationGmStub.install([CreationGmStub.ask()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "Hello")

    refute has_element?(view, "#creation-begin")
    render_hook(view, "begin", %{})
    refute_redirected(view)
    assert Repo.aggregate(GameSession, :count) == 0
  end

  test "Begin makes exactly one session", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am Senn, a human.")
    say(view, "A scholar.")

    view |> element("#creation-begin") |> render_click()
    assert_redirect(view)
    assert Repo.aggregate(GameSession, :count) == 1
  end

  test "Begin deletes only the begun draft; the player's other drafts stay", %{conn: conn} do
    {:ok, other} = CharacterDrafts.create("tf-tester", CC.new("tin_valley", seed_key: "other"))

    CreationGmStub.install([CreationGmStub.accept()])

    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am Senn, a human.")
    begun = Path.basename(assert_patch(view))

    view |> element("#creation-begin") |> render_click()
    assert_redirect(view)

    assert CharacterDrafts.fetch("tf-tester", begun, "tin_valley") == :error
    assert {:ok, _} = CharacterDrafts.fetch("tf-tester", other, "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 1
  end

  test "a conversation that ends without agreement offers Begin again, with a new draft", %{
    conn: conn
  } do
    max = Conversation.max_player_turns()
    CreationGmStub.install(List.duplicate(CreationGmStub.ask(), max))
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    for i <- 1..max, do: say(view, "line #{i}")

    {first_id, _} = CharacterDrafts.latest("tf-tester", "tin_valley") || {nil, nil}
    assert first_id == nil
    [%StoredDraft{id: first_id}] = Repo.all(StoredDraft)
    assert has_element?(view, "#creation-closed #creation-again", "Begin again")
    refute has_element?(view, "#creation-begin")

    view |> element("#creation-again") |> render_click()
    assert_patch(view, "/new/tin_valley")
    refute has_element?(view, "#creation-closed")
    refute has_element?(view, ~s([data-ms-role="player"]))
    assert has_element?(view, "#creation-form:not([disabled])")

    # The old row is kept; the next line makes a new row with its own id (and spend cap).
    assert Repo.aggregate(StoredDraft, :count) == 1
    CreationGmStub.install([CreationGmStub.ask()])
    say(view, "Hello again")

    assert Repo.aggregate(StoredDraft, :count) == 2
    assert {second_id, _} = CharacterDrafts.latest("tf-tester", "tin_valley")
    assert second_id != first_id
    assert_patch(view, "/new/tin_valley/#{second_id}")
  end

  test "Begin again is not offered or allowed while the talk is open", %{conn: conn} do
    CreationGmStub.install([CreationGmStub.ask()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "Hello")

    refute has_element?(view, "#creation-again")
    render_hook(view, "again", %{})
    assert has_element?(view, ~s([data-ms-role="player"]), "Hello")
    assert CharacterDrafts.latest("tf-tester", "tin_valley")
  end

  test "when the draft's row is gone (Begin in another tab), the talk goes on in a new draft and the player is told",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.ask(), CreationGmStub.ask()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am a human.")
    gone = Path.basename(assert_patch(view))

    # Another tab began the tale: the row is deleted.
    :ok = CharacterDrafts.delete("tf-tester", gone)
    assert Repo.aggregate(StoredDraft, :count) == 0

    say(view, "A scar on my palm.")

    # No crash: a new row, the URL moved to it, both lines kept, a note shown.
    assert [%StoredDraft{id: fresh}] = Repo.all(StoredDraft)
    assert fresh != gone
    assert_patch(view, "/new/tin_valley/#{fresh}")
    assert has_element?(view, ~s([data-ms-role="player"]), "I am a human.")
    assert has_element?(view, ~s([data-ms-role="player"]), "A scar on my palm.")
    assert render(view) =~ "continues as a new draft"

    # A reload of the new URL resumes the new draft.
    {:ok, _view, html} = live(conn, "/new/tin_valley/#{fresh}")
    assert html =~ "A scar on my palm."
  end

  describe "the open talk" do
    test "after the core is agreed the quill stays open; detail folds into the slip and paragraph; only Begin ends it",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.accept(),
        CreationGmStub.accept(%{
          "paragraph" =>
            "Senn came off the west road in a patched green cloak, wary of strangers.",
          "appearance" => "A patched green cloak.",
          "personality" => "Wary of strangers."
        }),
        # The GM forgets the core on the third reply: the parts keep it.
        %{"move" => "accept", "say" => "A scar, then.", "name" => nil, "people" => nil}
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()

      say(view, "I am Senn, a human miner.")
      assert has_element?(view, "#creation-agreed")
      assert has_element?(view, "#creation-begin")
      refute has_element?(view, "#slip-appearance")
      refute has_element?(view, "#creation-line[disabled]")

      say(view, "I wear a patched green cloak and I am wary of strangers.")
      assert has_element?(view, "#slip-appearance", "A patched green cloak.")
      assert has_element?(view, "#slip-personality", "Wary of strangers.")
      assert has_element?(view, "#creation-agreed", "patched green cloak, wary of strangers")
      assert has_element?(view, "#creation-begin")
      refute has_element?(view, "#creation-line[disabled]")

      say(view, "I have a scar across my palm.")
      assert has_element?(view, "#slip-name", "Senn")
      assert has_element?(view, "#creation-agreed", "patched green cloak, wary of strangers")
      assert has_element?(view, ~s([data-ms-role="gm"]), "A scar, then.")

      # The talk is saved with the draft, cues and all.
      assert {_id, %{conversation: %Conversation{slip: slip}, parts: parts}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")

      assert slip.appearance == "A patched green cloak."
      assert TalesForge.CharacterCreation.Parts.value(parts, "people") == "human"

      # Only the player ends it: Begin makes the character, with the cues on it.
      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["appearance"] == "A patched green cloak."
      assert character.definition["personality"] == "Wary of strangers."
      assert character.definition["backstory"] =~ "patched green cloak, wary of strangers"
      assert character.definition["slip"]["name"] == "Senn"
      assert character.race == "human"
      assert Repo.aggregate(GameSession, :count) == 1
    end

    test "a character with no cues has no empty cue keys", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.accept()])
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a human miner.")

      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      refute Map.has_key?(character.definition, "appearance")
      refute Map.has_key?(character.definition, "personality")
    end

    defp full_page_draft(agreed?) do
      canon = TalesForge.Game.WorldCanon.load("tin_valley")
      {:ok, accept} = TalesForge.CharacterCreation.Proposal.parse(CreationGmStub.accept(), canon)
      talk = Conversation.new("tin_valley")
      {:ok, talk} = Conversation.player_says(talk, "I am Senn, a human miner.")

      talk = %{talk | player_turns: Conversation.max_player_turns() - 1}
      parts = TalesForge.CharacterCreation.Parts
      set = if agreed?, do: parts.put_all(%{}, parts.writes(accept), :gm), else: %{}

      {:ok, id} =
        CharacterDrafts.create("tf-tester", %{
          CC.new("tin_valley")
          | conversation: talk,
            parts: set
        })

      id
    end

    test "the 24th line with the core agreed closes the quill with a calm note, and Begin stays",
         %{conn: conn} do
      id = full_page_draft(true)
      CreationGmStub.install([CreationGmStub.accept(%{"appearance" => "A green cloak."})])

      {:ok, view, html} = live(conn, "/new/tin_valley/#{id}")
      refute html =~ "The page is full"
      refute has_element?(view, "#creation-line[disabled]")

      say(view, "One last thing: a green cloak.")

      assert has_element?(view, "#creation-full", "The page is full")
      assert has_element?(view, "#creation-line[disabled]")
      assert has_element?(view, "#creation-write[disabled]")
      assert has_element?(view, "#creation-begin:not([disabled])")
      refute has_element?(view, "#creation-closed")
      refute has_element?(view, "#creation-again")
      assert has_element?(view, "#slip-appearance", "A green cloak.")

      "/play/" <> _ = begin_tale(view)
    end

    test "the 24th line without agreement keeps the Begin again path", %{conn: conn} do
      id = full_page_draft(false)
      CreationGmStub.install([CreationGmStub.ask()])

      {:ok, view, _html} = live(conn, "/new/tin_valley/#{id}")
      say(view, "Still nothing agreed.")

      assert has_element?(view, "#creation-closed #creation-again", "Begin again")
      refute has_element?(view, "#creation-full")
      refute has_element?(view, "#creation-begin")
      assert has_element?(view, "#creation-line[disabled]")
    end
  end

  describe "the live numbers on the slip" do
    defp shown_stats(view) do
      Map.new(~w(STR DEX CON INT WIS CHA), fn stat ->
        html = view |> element("#slip-stat-#{stat} .ms-slip-stat-value") |> render()
        [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
        {stat, value}
      end)
    end

    test "before agreement each stat and each scale shows a dash; after it, the derived numbers",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.ask(),
        CreationGmStub.accept(%{"str" => "strong", "int" => "weak", "openness" => "higher"})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "Hello")

      assert shown_stats(view) |> Map.values() |> Enum.uniq() == ["—"]
      assert has_element?(view, "#slip-ocean-openness .ms-scale-empty", "—")
      refute has_element?(view, ".ms-scale-marker")

      say(view, "I am Senn, a strong human miner, no scholar, curious about everything.")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      sheet = TalesForge.CharacterCreation.LiveSheet.sheet(draft)
      assert shown_stats(view) == Map.new(sheet["stats"], fn {k, v} -> {k, to_string(v)} end)
      assert has_element?(view, ".ms-scale-marker")
      refute has_element?(view, ".ms-scale-empty")

      # Begin makes the character the slip showed.
      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["stats"] == sheet["stats"]
      assert character.definition["ocean"] == sheet["ocean"]
    end

    test "a later accept that changes a leaning changes the numbers; one with no leanings keeps them",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.accept(%{"wis" => "strong"}),
        CreationGmStub.accept(%{"wis" => "weak"}),
        CreationGmStub.accept(%{"appearance" => "A grey cloak."})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()

      say(view, "I am Senn, a wise human miner.")
      wise = shown_stats(view)["WIS"]

      say(view, "On second thought, rather foolish.")
      foolish = shown_stats(view)["WIS"]
      assert String.to_integer(foolish) < String.to_integer(wise)

      say(view, "A grey cloak.")
      assert shown_stats(view)["WIS"] == foolish
    end

    test "OCEAN shows as word poles with a marker and no numbers; the stronger pole is marked",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.accept(%{"extraversion" => "lower", "conscientiousness" => "higher"})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a quiet, careful human miner.")

      carriage = view |> element("#slip-carriage") |> render()

      for word <-
            ["set in their ways", "curious", "careless", "careful", "private", "outgoing"] ++
              ["guarded", "trusting", "unshaken", "easily rattled"] do
        assert carriage =~ word
      end

      refute carriage |> String.replace(~r/style="[^"]*"/, "") =~ ~r/>\s*\d/

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      ocean = TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]

      # 1..10: three or less leans to the low word, eight or more to the high word.
      poles = %{
        "openness" => {"set in their ways", "curious"},
        "conscientiousness" => {"careless", "careful"},
        "extraversion" => {"private", "outgoing"},
        "agreeableness" => {"guarded", "trusting"},
        "neuroticism" => {"unshaken", "easily rattled"}
      }

      for {trait, {low, high}} <- poles do
        value = ocean[trait]
        strong = ~s(#slip-ocean-#{trait} [data-strong="true"])

        cond do
          value <= 3 -> assert has_element?(view, strong, low)
          value >= 8 -> assert has_element?(view, strong, high)
          true -> refute has_element?(view, strong)
        end
      end
    end

    test "the stronger pole is marked only at three or less and eight or more" do
      ocean = %{
        "openness" => 3,
        "conscientiousness" => 8,
        "extraversion" => 4,
        "agreeableness" => 7,
        "neuroticism" => 1
      }

      html = render_component(&TalesForgeWeb.CreationSheet.carriage/1, sheet: %{"ocean" => ocean})
      strong = ~r/data-strong="true"[^>]*>\s*([^<]+?)\s*</

      marked = strong |> Regex.scan(html, capture: :all_but_first) |> List.flatten()
      assert Enum.sort(marked) == ["careful", "set in their ways", "unshaken"]
    end
  end

  describe "tweaks on the slip" do
    defp stat_of(view, stat) do
      html = view |> element("#slip-stat-#{stat} .ms-slip-stat-value") |> render()
      [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
      String.to_integer(value)
    end

    defp agreed_view(conn, replies \\ [CreationGmStub.accept()]) do
      CreationGmStub.install(replies)
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a human miner.")
      view
    end

    defp total(view), do: Enum.sum(for s <- ~w(STR DEX CON INT WIS CHA), do: stat_of(view, s))

    test "nothing to tweak before agreement: the stat buttons and nudges are not live", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.ask()])
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "Hello")

      assert has_element?(view, "#slip-stat-STR button[disabled]")
      refute has_element?(view, ".ms-scale-nudge")
      refute has_element?(view, "#slip-stat-hint")
      render_click(view, "stat_pick", %{"stat" => "STR"})
      render_click(view, "ocean_nudge", %{"trait" => "openness", "dir" => "up"})
      assert {_id, %{adjustments: []}} = CharacterDrafts.latest("tf-tester", "tin_valley")
    end

    test "two taps move one point; the total stays; the draft and Begin keep it", %{conn: conn} do
      view = agreed_view(conn)
      before = %{cha: stat_of(view, "CHA"), str: stat_of(view, "STR"), total: total(view)}

      view |> element("#slip-stat-CHA button") |> render_click()
      assert has_element?(view, ~s(#slip-stat-CHA button[data-picked="true"]))
      assert has_element?(view, "#slip-stat-hint", "CHA again")

      view |> element("#slip-stat-STR button") |> render_click()
      refute has_element?(view, ~s([data-picked="true"]))
      assert stat_of(view, "CHA") == before.cha - 1
      assert stat_of(view, "STR") == before.str + 1
      assert total(view) == before.total

      assert {_id, %{adjustments: [{:swap, "CHA", "STR"}]}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")

      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["stats"]["STR"] == before.str + 1
    end

    test "the same stat twice cancels; a stat at the ceiling cannot take", %{conn: conn} do
      view = agreed_view(conn)
      view |> element("#slip-stat-WIS button") |> render_click()
      view |> element("#slip-stat-WIS button") |> render_click()
      refute has_element?(view, ~s([data-picked="true"]))
      assert {_id, %{adjustments: []}} = CharacterDrafts.latest("tf-tester", "tin_valley")

      room = 18 - stat_of(view, "STR")

      for _ <- 1..room do
        view |> element("#slip-stat-CHA button") |> render_click()
        view |> element("#slip-stat-STR button") |> render_click()
      end

      assert stat_of(view, "STR") == 18
      view |> element("#slip-stat-CHA button") |> render_click()
      assert has_element?(view, "#slip-stat-STR button[disabled]")

      # A forged tap past the ceiling does nothing.
      render_click(view, "stat_pick", %{"stat" => "STR"})
      assert stat_of(view, "STR") == 18

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert length(draft.adjustments) == room
    end

    test "a nudge moves the marker one step and is kept; at an end the nudge is disabled",
         %{conn: conn} do
      view = agreed_view(conn)
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      start = TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]["openness"]

      view
      |> element(~s(#slip-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments == [{:nudge, "openness", :up}]
      assert TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]["openness"] == start + 1

      for _ <- 1..12,
          not has_element?(view, ~s(#slip-ocean-openness .ms-scale-nudge-down[disabled])) do
        view |> element("#slip-ocean-openness .ms-scale-nudge-down") |> render_click()
      end

      assert has_element?(view, ~s(#slip-ocean-openness .ms-scale-nudge-down[disabled]))
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]["openness"] == 1

      assert has_element?(
               view,
               ~s(#slip-ocean-openness [data-strong="true"]),
               "set in their ways"
             )
    end

    test "a later accept that no longer fits a tweak drops it and says so; the rest stay",
         %{conn: conn} do
      view =
        agreed_view(conn, [
          CreationGmStub.accept(),
          CreationGmStub.accept(%{"str" => "strong", "appearance" => "Broad shoulders."})
        ])

      room = 18 - stat_of(view, "STR")

      for _ <- 1..room do
        view |> element("#slip-stat-CHA button") |> render_click()
        view |> element("#slip-stat-STR button") |> render_click()
      end

      view
      |> element(~s(#slip-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      refute has_element?(view, "#slip-stat-note")

      say(view, "I am very strong, with broad shoulders.")

      assert stat_of(view, "STR") == 18
      assert has_element?(view, "#slip-stat-note", "no longer fit")
      assert has_element?(view, "#slip-stat-note", "move from CHA to STR")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert {:nudge, "openness", :up} in draft.adjustments
      assert Enum.count(draft.adjustments, &match?({:swap, _, _}, &1)) == max(room - 2, 0)

      # The note clears on the next tweak that holds.
      view
      |> element(~s(#slip-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      refute has_element?(view, "#slip-stat-note")
    end
  end

  describe "the tweak controls" do
    import Phoenix.LiveViewTest, only: [render_component: 2]

    @sheet %{
      "stats" => %{"STR" => 18, "DEX" => 3, "CON" => 12, "INT" => 12, "WIS" => 12, "CHA" => 12},
      "ocean" => %{
        "openness" => 10,
        "conscientiousness" => 1,
        "extraversion" => 5,
        "agreeableness" => 5,
        "neuroticism" => 5
      }
    }

    test "everything is disabled while the GM is thinking" do
      stats =
        render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet, thinking: true)

      carriage =
        render_component(&TalesForgeWeb.CreationSheet.carriage/1, sheet: @sheet, thinking: true)

      assert length(Regex.scan(~r/<button[^>]*disabled/, stats)) == 6
      assert length(Regex.scan(~r/<button[^>]*disabled/, carriage)) == 10
    end

    test "a stat at the floor cannot give, one at the ceiling cannot take, a marker at an end stops" do
      give = render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet)
      assert give =~ ~r/phx-value-stat="DEX"[^>]*disabled/
      refute give =~ ~r/phx-value-stat="STR"[^>]*disabled/

      take =
        render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet, from: "CON")

      assert take =~ ~r/phx-value-stat="STR"[^>]*disabled/
      refute take =~ ~r/phx-value-stat="DEX"[^>]*disabled/

      carriage = render_component(&TalesForgeWeb.CreationSheet.carriage/1, sheet: @sheet)
      assert carriage =~ ~r/aria-label="Toward curious"[^>]*disabled/
      assert carriage =~ ~r/aria-label="Toward careless"[^>]*disabled/
      refute carriage =~ ~r/aria-label="Toward set in their ways"[^>]*disabled/
    end

    test "the note for dropped tweaks names each one" do
      assert TalesForgeWeb.CreationSheetStats.dropped_note([]) == nil

      assert TalesForgeWeb.CreationSheetStats.dropped_note([{:swap, "CHA", "STR"}]) ==
               "Your move from CHA to STR no longer fits, so it was dropped."

      assert TalesForgeWeb.CreationSheetStats.dropped_note([
               {:swap, "CHA", "STR"},
               {:nudge, "openness", :up}
             ]) ==
               "Your move from CHA to STR and your nudge toward curious no longer fit, so they were dropped."
    end
  end
end
