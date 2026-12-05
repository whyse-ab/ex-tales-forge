defmodule TalesForgeWeb.CreationFlowTest do
  @moduledoc """
  The whole new creation flow at `/new/:adventure`, with the canned stub GM
  (config `:creation_gm_adapter` in test): prologue, conversation, the
  page, "Begin the tale", and the game opens. No model is called.
  """
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.CharacterCreation, as: CC
  alias TalesForge.CharacterCreation.Adjustments.Net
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

  test "prologue, then the conversation, a proposal fills the page, Begin creates a legal character, play opens",
       %{conn: conn} do
    # 1. The prologue comes first; the quill is not there yet.
    {:ok, view, html} = live(conn, "/new/tin_valley")
    assert html =~ "This is a tale of tin country"
    assert has_element?(view, "#creation-prologue button", "Turn the page")
    refute has_element?(view, "#creation-form")

    # 2. Turn the page: the GM's fixed opening line, an empty page; Begin is there but disabled.
    view |> element("#creation-prologue button") |> render_click()
    assert has_element?(view, ~s([data-ms-role="gm"]), "Here begins a tale. Who will you be?")
    assert has_element?(view, "#part-title", "Not yet named")
    assert has_element?(view, "#creation-begin[disabled]")
    assert has_element?(view, "#creation-begin-note", "Still needed")

    # 3. The stub asks one question; then the proposal fills the page.
    say(view, "I am Senn, a dwarf man, a warrior who was a miner.")
    assert has_element?(view, ~s([data-ms-role="gm"]), "What name are you known by")
    assert has_element?(view, "#creation-begin[disabled]")

    say(view, "A hard hand off the west road.")
    assert has_element?(view, "#part-name", "Senn")
    assert has_element?(view, "#part-origin", "Miner")
    assert has_element?(view, "#part-story-value", "Senn came in from the road")
    assert has_element?(view, "#creation-begin:not([disabled])")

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

    # The tale and the talk are kept with the character. The slip is gone.
    assert character.definition["backstory"] =~ "Senn came in from the road"
    refute Map.has_key?(character.definition, "slip")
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

  test "Begin is a Derive result: the player's people, class and origin", %{conn: conn} do
    CreationGmStub.install([CreationGmStub.fill()])

    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "An elven male ranger, once a hunter. Senn.")

    "/play/" <> id = begin_tale(view)
    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert {character.race, character.class} == {"elf", "ranger"}
    assert character.definition["creation"]["model"] == "point_buy"
    assert length(character.definition["creation"]["race_picks"]) == 1
  end

  test "Begin is shown but disabled until the core is set, and a forged event does nothing", %{
    conn: conn
  } do
    CreationGmStub.install([CreationGmStub.say()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "Hello")

    assert has_element?(view, "#creation-begin[disabled]", "Begin the tale")

    assert has_element?(
             view,
             "#creation-begin-note",
             "Still needed: a name, a sex, a people, a calling and a past. Choose Male or Female under Sex."
           )

    render_hook(view, "begin", %{})
    refute_redirected(view)
    assert Repo.aggregate(GameSession, :count) == 0
  end

  test "Begin makes exactly one session", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am Senn, a human man, a warrior.")
    say(view, "A scholar.")

    view |> element("#creation-begin") |> render_click()
    assert_redirect(view)
    assert Repo.aggregate(GameSession, :count) == 1
  end

  test "a character made before the sex part, with they/them, still loads and plays", %{
    conn: conn
  } do
    CreationGmStub.install([CreationGmStub.fill()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am Senn, a human man, a warrior, a miner.")
    "/play/" <> id = path = begin_tale(view)

    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert character.definition["sex"] == "male"

    legacy = character.definition |> Map.delete("sex") |> Map.put("pronouns", "they/them")
    character |> Ecto.Changeset.change(definition: legacy) |> Repo.update!()

    reloaded = Repo.get!(GameCharacter, character.id)
    assert TalesForge.CharacterCreation.Sex.of_definition(reloaded.definition) == nil

    {:ok, play, html} = live(conn, path)
    assert html =~ "Senn"
    play |> form("#action-form", %{message: "I look around the inn."}) |> render_submit()
    render(play)
    assert has_element?(play, "[id$='-player']", "I look around the inn.")
  end

  test "Begin on a page that is behind makes no session: the row is the other window's, and the page shows it",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.fill()])
    {:ok, old, _html} = live(conn, "/new/tin_valley")
    old |> element("#creation-prologue button") |> render_click()
    say(old, "I am Senn, a human man, a warrior miner.")
    id = Path.basename(assert_patch(old))

    {:ok, new, _html} = live(conn, "/new/tin_valley/#{id}")
    new |> element("#part-name-change") |> render_click()
    new |> form("#part-name-form", %{"text" => "Brin"}) |> render_submit()

    old |> element("#creation-begin") |> render_click()

    refute_redirected(old)
    assert Repo.aggregate(GameSession, :count) == 0
    assert {:ok, row} = CharacterDrafts.fetch("tf-tester", id, "tin_valley")
    assert CC.Parts.value(row.parts, "name") == "Brin"
    assert has_element?(old, "#part-name-value", "Brin")
    assert render(old) =~ ~r/the tale has not begun|the page shows the latest/

    # Seen now, it begins.
    old |> element("#creation-begin") |> render_click()
    assert "/play/" <> _ = elem(assert_redirect(old), 0)
    assert Repo.aggregate(GameSession, :count) == 1
  end

  test "Begin deletes only the begun draft; the player's other drafts stay", %{conn: conn} do
    {:ok, other} = CharacterDrafts.create("tf-tester", CC.new("tin_valley", seed_key: "other"))

    CreationGmStub.install([CreationGmStub.fill()])

    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am Senn, a human man, a warrior, a miner.")
    begun = Path.basename(assert_patch(view))

    view |> element("#creation-begin") |> render_click()
    assert_redirect(view)

    assert CharacterDrafts.fetch("tf-tester", begun, "tin_valley") == :error
    assert {:ok, _} = CharacterDrafts.fetch("tf-tester", other, "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 1
  end

  test "a 25th line is kept on the same draft: there is no Begin again and the quill stays open",
       %{conn: conn} do
    CreationGmStub.install(List.duplicate(CreationGmStub.say(), 25))
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "line 1")
    {first_id, _} = CharacterDrafts.latest("tf-tester", "tin_valley")
    for i <- 2..25, do: say(view, "line #{i}")

    refute has_element?(view, "#creation-again")
    refute has_element?(view, "#creation-closed")
    refute has_element?(view, "#creation-full")
    refute has_element?(view, "#creation-line[disabled]")
    assert has_element?(view, ~s([data-ms-role="player"]), "line 25")
    assert {^first_id, _} = CharacterDrafts.latest("tf-tester", "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 1
  end

  test "when the draft's row is gone (Begin in another tab), the talk goes on in a new draft and the player is told",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.say(), CreationGmStub.say()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue button") |> render_click()
    say(view, "I am a human.")
    gone = Path.basename(assert_patch(view))

    # Another tab began the tale: the row is deleted.
    Repo.delete!(Repo.get!(StoredDraft, gone))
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
    test "after the core is set the quill stays open; detail folds into the page; only Begin ends it",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(),
        CreationGmStub.fill(%{
          "paragraph" =>
            "Senn came off the west road in a patched green cloak, wary of strangers.",
          "appearance" => "A patched green cloak.",
          "personality" => "Wary of strangers."
        }),
        # The GM forgets the core on the third reply: the parts keep it.
        %{"say" => "A scar, then.", "name" => nil}
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()

      say(view, "I am Senn, a human man, a warrior miner.")
      assert has_element?(view, "#part-story-value", "Senn came off the west road")
      assert has_element?(view, "#creation-begin:not([disabled])")
      assert has_element?(view, ~s(#part-look-value[data-empty="true"]))
      refute has_element?(view, "#creation-line[disabled]")

      say(view, "I wear a patched green cloak and I am wary of strangers.")
      assert has_element?(view, "#part-look-value", "A patched green cloak.")
      assert has_element?(view, "#part-look-by", "GM's suggestion")
      assert has_element?(view, "#part-carry-value", "Wary of strangers.")
      assert has_element?(view, "#part-story-value", "patched green cloak, wary of strangers")
      assert has_element?(view, "#creation-begin")
      refute has_element?(view, "#creation-line[disabled]")

      say(view, "I have a scar across my palm.")
      assert has_element?(view, "#part-name", "Senn")
      assert has_element?(view, "#part-story-value", "patched green cloak, wary of strangers")
      assert has_element?(view, ~s([data-ms-role="gm"]), "A scar, then.")

      # The talk is saved with the draft, cues and all.
      assert {_id, %{parts: parts}} = CharacterDrafts.latest("tf-tester", "tin_valley")

      assert TalesForge.CharacterCreation.Parts.value(parts, "look") == "A patched green cloak."
      assert TalesForge.CharacterCreation.Parts.value(parts, "people") == "human"

      # Only the player ends it: Begin makes the character, with the cues on it.
      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["appearance"] == "A patched green cloak."
      assert character.definition["personality"] == "Wary of strangers."
      assert character.definition["backstory"] =~ "patched green cloak, wary of strangers"
      refute Map.has_key?(character.definition, "slip")
      assert character.race == "human"
      assert Repo.aggregate(GameSession, :count) == 1
    end

    test "a character with no cues has no empty cue keys", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill()])
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a human man, a warrior miner.")

      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      refute Map.has_key?(character.definition, "appearance")
      refute Map.has_key?(character.definition, "personality")
    end

    test "the 25th line with the parts ready keeps the quill open and Begin", %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(),
        CreationGmStub.fill(%{"appearance" => "A green cloak."})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a human man, a warrior miner.")
      assert has_element?(view, "#creation-begin")

      # Twenty-three more lines, then a 25th, all after the core is set.
      CreationGmStub.install(
        List.duplicate(CreationGmStub.fill(%{"appearance" => "A green cloak."}), 24)
      )

      for i <- 2..25, do: say(view, "still here #{i}")

      refute has_element?(view, "#creation-full")
      refute has_element?(view, "#creation-line[disabled]")
      refute has_element?(view, "#creation-write[disabled]")
      assert has_element?(view, "#creation-begin:not([disabled])")
      refute has_element?(view, "#creation-closed")
      refute has_element?(view, "#creation-again")
      assert has_element?(view, "#part-look-value", "A green cloak.")

      "/play/" <> _ = begin_tale(view)
    end

    test "a spend cap leaves the parts and Begin in place, and the quill stays open", %{
      conn: conn
    } do
      CreationGmStub.install([
        CreationGmStub.fill(),
        {:error, {:spend_cap, :draft}}
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a human man, a warrior miner.")
      assert has_element?(view, "#creation-begin")
      assert has_element?(view, "#part-name", "Senn")

      say(view, "I wear a green cloak.")

      assert has_element?(view, ~s([data-ms-role="gm"]), "The Game Master is resting")
      assert has_element?(view, "#creation-begin:not([disabled])")
      refute has_element?(view, "#creation-line[disabled]")
      refute has_element?(view, "#creation-full")
      assert has_element?(view, "#part-name", "Senn")

      "/play/" <> _ = begin_tale(view)
    end
  end

  describe "the live numbers on the page" do
    defp shown_stats(view) do
      Map.new(~w(STR DEX CON INT WIS CHA), fn stat ->
        html = view |> element("#sheet-stat-#{stat} .ms-sheet-stat-value") |> render()
        [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
        {stat, value}
      end)
    end

    test "before the core is set each stat and each scale shows a dash; after it, the derived numbers",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.say(),
        CreationGmStub.fill(%{"str" => "strong", "int" => "weak", "openness" => "higher"})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "Hello")

      assert shown_stats(view) |> Map.values() |> Enum.uniq() == ["—"]
      assert has_element?(view, "#sheet-ocean-openness .ms-scale-empty", "—")
      refute has_element?(view, ".ms-scale-marker")

      say(
        view,
        "I am Senn, a strong human man, a warrior miner, no scholar, curious about everything."
      )

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      sheet = TalesForge.CharacterCreation.LiveSheet.sheet(draft)
      assert shown_stats(view) == Map.new(sheet["stats"], fn {k, v} -> {k, to_string(v)} end)
      assert has_element?(view, ".ms-scale-marker")
      refute has_element?(view, ".ms-scale-empty")

      # Begin makes the character the page showed.
      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["stats"] == sheet["stats"]
      assert character.definition["ocean"] == sheet["ocean"]
    end

    test "a later GM fill that changes a leaning changes the numbers; one with no leanings keeps them",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(%{"wis" => "strong"}),
        CreationGmStub.fill(%{"wis" => "weak"}),
        CreationGmStub.fill(%{"appearance" => "A grey cloak."})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()

      say(view, "I am Senn, a wise human man, a warrior miner.")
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
        CreationGmStub.fill(%{"extraversion" => "lower", "conscientiousness" => "higher"})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a quiet, careful human man, a warrior miner.")

      carriage = view |> element("#sheet-carriage") |> render()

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
        strong = ~s(#sheet-ocean-#{trait} [data-strong="true"])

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

  describe "tweaks on the page" do
    defp stat_of(view, stat) do
      html = view |> element("#sheet-stat-#{stat} .ms-sheet-stat-value") |> render()
      [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
      String.to_integer(value)
    end

    defp ready_view(conn, replies \\ [CreationGmStub.fill()]) do
      CreationGmStub.install(replies)
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "I am Senn, a human man, a warrior miner.")
      view
    end

    defp total(view), do: Enum.sum(for s <- ~w(STR DEX CON INT WIS CHA), do: stat_of(view, s))

    test "nothing to tweak before the core is set: the stat buttons and nudges are not live", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.say()])
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue button") |> render_click()
      say(view, "Hello")

      assert has_element?(view, "#sheet-stat-STR button[disabled]")
      refute has_element?(view, ".ms-scale-nudge")
      refute has_element?(view, "#sheet-stat-hint")
      render_click(view, "stat_pick", %{"stat" => "STR"})
      render_click(view, "ocean_nudge", %{"trait" => "openness", "dir" => "up"})

      assert {_id, %{adjustments: %{stats: %{}, ocean: %{}}}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")
    end

    test "two taps move one point; the total stays; the draft and Begin keep it", %{conn: conn} do
      view = ready_view(conn)
      before = %{cha: stat_of(view, "CHA"), str: stat_of(view, "STR"), total: total(view)}

      view |> element("#sheet-stat-CHA button") |> render_click()
      assert has_element?(view, ~s(#sheet-stat-CHA button[data-picked="true"]))
      assert has_element?(view, "#sheet-stat-hint", "CHA again")

      view |> element("#sheet-stat-STR button") |> render_click()
      refute has_element?(view, ~s([data-picked="true"]))
      assert stat_of(view, "CHA") == before.cha - 1
      assert stat_of(view, "STR") == before.str + 1
      assert total(view) == before.total

      assert {_id, %{adjustments: %{stats: %{"CHA" => -1, "STR" => 1}}}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")

      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["stats"]["STR"] == before.str + 1
    end

    test "the same stat twice cancels; a stat at the ceiling cannot take", %{conn: conn} do
      view = ready_view(conn)
      view |> element("#sheet-stat-WIS button") |> render_click()
      view |> element("#sheet-stat-WIS button") |> render_click()
      refute has_element?(view, ~s([data-picked="true"]))

      assert {_id, %{adjustments: %{stats: %{}}}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")

      # A swap and its way back leave nothing in the store.
      view |> element("#sheet-stat-CHA button") |> render_click()
      view |> element("#sheet-stat-WIS button") |> render_click()
      view |> element("#sheet-stat-WIS button") |> render_click()
      view |> element("#sheet-stat-CHA button") |> render_click()

      assert {_id, %{adjustments: %{stats: %{}}}} =
               CharacterDrafts.latest("tf-tester", "tin_valley")

      room = 18 - stat_of(view, "STR")

      for _ <- 1..room do
        view |> element("#sheet-stat-CHA button") |> render_click()
        view |> element("#sheet-stat-STR button") |> render_click()
      end

      assert stat_of(view, "STR") == 18
      view |> element("#sheet-stat-CHA button") |> render_click()
      assert has_element?(view, "#sheet-stat-STR button[disabled]")

      # A forged tap past the ceiling does nothing.
      render_click(view, "stat_pick", %{"stat" => "STR"})
      assert stat_of(view, "STR") == 18

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.stats == %{"CHA" => -room, "STR" => room}
    end

    test "a nudge moves the marker one step and is kept; at an end the nudge is disabled",
         %{conn: conn} do
      view = ready_view(conn)
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      start = TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]["openness"]

      view
      |> element(~s(#sheet-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments == %Net{stats: %{}, ocean: %{"openness" => 1}}
      assert TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]["openness"] == start + 1

      for _ <- 1..12,
          not has_element?(view, ~s(#sheet-ocean-openness .ms-scale-nudge-down[disabled])) do
        view |> element("#sheet-ocean-openness .ms-scale-nudge-down") |> render_click()
      end

      assert has_element?(view, ~s(#sheet-ocean-openness .ms-scale-nudge-down[disabled]))
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert TalesForge.CharacterCreation.LiveSheet.sheet(draft)["ocean"]["openness"] == 1

      assert has_element?(
               view,
               ~s(#sheet-ocean-openness [data-strong="true"]),
               "set in their ways"
             )
    end

    test "a later GM fill that no longer fits a tweak parks it with its reason; Discard lets it go",
         %{conn: conn} do
      view =
        ready_view(conn, [
          CreationGmStub.fill(),
          CreationGmStub.fill(%{"str" => "strong", "appearance" => "Broad shoulders."})
        ])

      room = 18 - stat_of(view, "STR")

      for _ <- 1..room do
        view |> element("#sheet-stat-CHA button") |> render_click()
        view |> element("#sheet-stat-STR button") |> render_click()
      end

      view
      |> element(~s(#sheet-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      refute has_element?(view, "#sheet-parked")

      say(view, "I am very strong, with broad shoulders.")

      assert stat_of(view, "STR") == 18
      parked = min(2, room)
      assert has_element?(view, "#sheet-parked", "come back by themselves")
      assert has_element?(view, "#sheet-parked-0", "move from CHA to STR")
      assert has_element?(view, "#sheet-parked-0", "STR would go above 18")

      # Nothing is deleted: the net tweaks are all still on the draft.
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")

      assert draft.adjustments == %Net{
               stats: %{"CHA" => -room, "STR" => room},
               ocean: %{"openness" => 1}
             }

      # Discard lets one parked step go, for good.
      view |> element("#sheet-parked-0 button", "Discard") |> render_click()
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.stats == %{"CHA" => -(room - 1), "STR" => room - 1}
      assert has_element?(view, "#sheet-parked-0") == parked > 1
      refute has_element?(view, "#sheet-parked-0", "(×#{parked})")
      assert stat_of(view, "STR") == 18

      # A forged discard of a step that is not parked does nothing.
      render_click(view, "tweak_discard", %{"kind" => "nudge", "a" => "openness", "b" => "up"})
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.ocean == %{"openness" => 1}
    end

    test "Discard on a page that is behind checks the fresh row: a step another window already let go is not undone again",
         %{conn: conn} do
      old =
        ready_view(conn, [
          CreationGmStub.fill(),
          CreationGmStub.fill(%{"str" => "strong", "appearance" => "Broad shoulders."})
        ])

      room = 18 - stat_of(old, "STR")

      for _ <- 1..room do
        old |> element("#sheet-stat-CHA button") |> render_click()
        old |> element("#sheet-stat-STR button") |> render_click()
      end

      say(old, "I am very strong, with broad shoulders.")
      assert has_element?(old, "#sheet-parked-0", "STR would go above 18")
      {id, _draft} = CharacterDrafts.latest("tf-tester", "tin_valley")

      # Another window lets every parked step go; the old page still shows them.
      {:ok, new, _html} = live(conn, "/new/tin_valley/#{id}")

      for _ <- 1..min(2, room),
          do: new |> element("#sheet-parked-0 button", "Discard") |> render_click()

      refute has_element?(new, "#sheet-parked")
      {_id, left} = CharacterDrafts.latest("tf-tester", "tin_valley")

      old |> element("#sheet-parked-0 button", "Discard") |> render_click()

      # Nothing was undone a second time, and the page says so.
      {_id, after_discard} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert after_discard.adjustments == left.adjustments
      assert render(old) =~ "Not saved"
      refute has_element?(old, "#sheet-parked")
    end

    test "a tweak while the GM thinks is kept when the answer arrives", %{conn: conn} do
      view =
        ready_view(conn, [
          CreationGmStub.fill(),
          {:hold, CreationGmStub.fill(%{"appearance" => "Broad shoulders."})}
        ])

      before = stat_of(view, "STR")
      view |> form("#creation-form", %{"line" => "Broad shoulders."}) |> render_submit()
      assert_receive {:creation_gm_held, gm}

      view |> element("#sheet-stat-CHA button") |> render_click()
      view |> element("#sheet-stat-STR button") |> render_click()
      assert stat_of(view, "STR") == before + 1

      send(gm, :release)
      render_async(view)

      assert stat_of(view, "STR") == before + 1
      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.stats == %{"CHA" => -1, "STR" => 1}
      assert TalesForge.CharacterCreation.Parts.value(draft.parts, "look") == "Broad shoulders."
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

    test "everything is disabled while the tale is beginning" do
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

    test "each parked step is named with its reason and a 44px Discard button" do
      parked = [
        {{:swap, "CHA", "STR"}, :final_high},
        {{:swap, "CHA", "STR"}, :final_high},
        {{:swap, "WIS", "DEX"}, :base_low},
        {{:nudge, "openness", :up}, :ocean_end}
      ]

      html =
        render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet, parked: parked)

      assert html =~ "Your move from CHA to STR (×2): STR would go above 18."

      assert html =~
               "Your move from WIS to DEX: WIS would go below 3 before the people&#39;s bonus."

      assert html =~ "Your nudge toward curious: the scale ends there."
      assert length(Regex.scan(~r/phx-click="tweak_discard"/, html)) == 3

      refute render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet) =~
               "sheet-parked"
    end
  end
end
