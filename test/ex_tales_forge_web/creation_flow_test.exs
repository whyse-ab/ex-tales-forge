defmodule TalesForgeWeb.CreationFlowTest do
  @moduledoc """
  The whole new creation flow at `/new/:adventure`, with the canned stub GM
  (config `:creation_gm_adapter` in test): prologue, conversation, the
  page, "Begin the tale", and the game opens. No model is called.
  """
  # async: false - CreationGmStub keeps its script and pid in global state, which is not async-safe
  use TalesForgeWeb.ConnCase, async: false
  # render_async/1 waits only 100ms; busy parallel CI runners can need more.
  # It returns as soon as the task ends, so a higher ceiling adds no wait.
  @async_timeout 5_000

  import Phoenix.LiveViewTest

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.Adjustments.Net
  alias TalesForge.Characters.Creation.Draft
  alias TalesForge.Characters.Drafts
  alias TalesForge.Characters.Drafts.StoredDraft
  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.CreationGmStub
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Game.Sessions
  alias TalesForge.Repo

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp say(view, text) do
    view |> form("#creation-form", %{"line" => text}) |> render_submit()
    render_async(view, @async_timeout)
  end

  defp begin_tale(view), do: begin_the_tale(view)

  test "prologue, then the conversation, a proposal fills the page, Begin creates a legal character, play opens",
       %{conn: conn} do
    # 1. The prologue comes first; the quill is not there yet.
    {:ok, view, html} = live(conn, "/new/tin_valley")
    assert html =~ "You were the last one Elin Harrow hired."
    assert has_element?(view, "#creation-prologue .ms-prologue-turn[phx-click=turn_page]")
    refute has_element?(view, "#creation-form")

    # 2. Turn the page: the GM's fixed opening line, an empty page; no Begin yet.
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    assert has_element?(view, ~s([data-turn="gm"]), "Here begins a tale. Who will you be?")
    assert has_element?(view, "#part-title", "Not yet named")
    refute has_element?(view, "#creation-begin")
    assert has_element?(view, "#creation-needed", "Still needed")

    # 3. The stub asks one question; then the proposal fills the page.
    say(view, "A dwarf man, a warrior who was a miner.")
    assert has_element?(view, ~s([data-turn="gm"]), "What name are you known by")
    refute has_element?(view, "#creation-begin")

    say(view, "I am Senn, a hard hand off the west road.")
    assert has_element?(view, "#part-name", "Senn")
    assert has_element?(view, "#part-origin", "Miner")
    assert has_element?(view, "#part-story-value", "Senn came in from the road")
    assert has_element?(view, "#creation-begin:not([disabled])")

    # 4. Begin the tale: a session, a legal character, the draft gone, the game opens.
    path = begin_tale(view)
    assert "/play/" <> id = path
    refute Drafts.latest("tf-tester", "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 0

    session = Sessions.get_session!(id)
    assert session.name == "Swords of Tin Valley · Senn"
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
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "An elven male ranger, once a hunter. Senn.")

    "/play/" <> id = begin_tale(view)
    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert {character.race, character.class} == {"elf", "ranger"}
    assert character.definition["creation"]["model"] == "point_buy"
    assert length(character.definition["creation"]["race_picks"]) == 1
  end

  test "Begin is absent until the core is set, and a forged event does nothing", %{
    conn: conn
  } do
    CreationGmStub.install([CreationGmStub.say()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "Hello")

    refute has_element?(view, "#creation-begin")

    assert has_element?(view, "#creation-needed", "a name")
    assert has_element?(view, "#creation-needed", "a past")

    render_hook(view, "begin", %{})
    refute_redirected(view)
    assert Repo.aggregate(GameSession, :count) == 0
  end

  test "one click on Begin with a blank look and bearing opens /play at once, with no fill call",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "I am Senn, a human man, a warrior.")
    say(view, "I used to be a scholar.")

    for id <- ~w(part-look part-carry) do
      assert has_element?(view, "#" <> id, "Not yet set")
    end

    view |> element("#creation-begin") |> render_click()
    assert {"/play/" <> _id, _flash} = assert_redirect(view)
  end

  test "Begin makes exactly one session", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "I am Senn, a human man, a warrior.")
    say(view, "I used to be a scholar.")

    path = begin_the_tale(view)
    assert String.starts_with?(path, "/play/")
    assert Repo.aggregate(GameSession, :count) == 1
  end

  test "a character made before the sex part, with they/them, still loads and plays", %{
    conn: conn
  } do
    CreationGmStub.install([CreationGmStub.fill()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "I am Senn, a human man, a warrior, a miner.")
    "/play/" <> id = path = begin_tale(view)

    character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
    assert character.definition["sex"] == "male"

    legacy = character.definition |> Map.delete("sex") |> Map.put("pronouns", "they/them")
    character |> Ecto.Changeset.change(definition: legacy) |> Repo.update!()

    reloaded = Repo.get!(GameCharacter, character.id)
    assert TalesForge.Characters.Creation.Sex.of_definition(reloaded.definition) == nil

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
    old |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(old, "I am Senn, a human man, a warrior miner.")
    id = Path.basename(assert_patch(old))

    {:ok, new, _html} = live(conn, "/new/tin_valley/#{id}")
    new |> element("#part-name-edit") |> render_click()
    new |> form("#part-name-form", %{"text" => "Brin"}) |> render_submit()

    old |> element("#creation-begin") |> render_click()

    refute_redirected(old)
    assert Repo.aggregate(GameSession, :count) == 0
    assert {:ok, row} = Drafts.fetch("tf-tester", id, "tin_valley")
    assert CC.Parts.value(row.parts, "name") == "Brin"
    assert has_element?(old, "#part-name-value", "Brin")
    assert render(old) =~ ~r/begun yet|the page shows the latest/

    # Seen now, it begins.
    path = begin_the_tale(old)
    assert String.starts_with?(path, "/play/")
    assert Repo.aggregate(GameSession, :count) == 1
  end

  test "Begin deletes only the begun draft; the player's other drafts stay", %{conn: conn} do
    {:ok, other} = Drafts.create("tf-tester", CC.new("tin_valley", seed_key: "other"))

    CreationGmStub.install([CreationGmStub.fill()])

    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "I am Senn, a human man, a warrior, a miner.")
    begun = Path.basename(assert_patch(view))

    path = begin_the_tale(view)
    assert String.starts_with?(path, "/play/")

    assert Drafts.fetch("tf-tester", begun, "tin_valley") == :error
    assert {:ok, _} = Drafts.fetch("tf-tester", other, "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 1
  end

  test "a 25th line is kept on the same draft: there is no Begin again and the quill stays open",
       %{conn: conn} do
    CreationGmStub.install(List.duplicate(CreationGmStub.say(), 25))
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
    say(view, "line 1")
    {first_id, _} = Drafts.latest("tf-tester", "tin_valley")
    for i <- 2..25, do: say(view, "line #{i}")

    refute has_element?(view, "#creation-again")
    refute has_element?(view, "#creation-closed")
    refute has_element?(view, "#creation-full")
    refute has_element?(view, "#creation-line[disabled]")
    assert has_element?(view, ~s([data-turn="player"]), "line 25")
    assert {^first_id, _} = Drafts.latest("tf-tester", "tin_valley")
    assert Repo.aggregate(StoredDraft, :count) == 1
  end

  test "when the draft's row is gone (Begin in another tab), the talk goes on in a new draft and the player is told",
       %{conn: conn} do
    CreationGmStub.install([CreationGmStub.say(), CreationGmStub.say()])
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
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
    assert has_element?(view, ~s([data-turn="player"]), "I am a human.")
    assert has_element?(view, ~s([data-turn="player"]), "A scar on my palm.")
    assert render(view) =~ "continues on a new one"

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
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()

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
      assert has_element?(view, ~s([data-turn="gm"]), "A scar, then.")

      # The talk is saved with the draft, cues and all.
      assert {_id, %{parts: parts}} = Drafts.latest("tf-tester", "tin_valley")

      assert TalesForge.Characters.Creation.Parts.value(parts, "look") == "A patched green cloak."
      assert TalesForge.Characters.Creation.Parts.value(parts, "people") == "human"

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
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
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
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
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
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
      say(view, "I am Senn, a human man, a warrior miner.")
      assert has_element?(view, "#creation-begin")
      assert has_element?(view, "#part-name", "Senn")

      say(view, "I wear a green cloak.")

      assert has_element?(view, ~s([data-turn="gm"]), "The Game Master is resting")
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
        selector =
          if has_element?(view, "#sheet-stat-#{stat} .ms-slider-thumb"),
            do: "#sheet-stat-#{stat} .ms-slider-thumb",
            else: "#sheet-stat-#{stat} .ms-scale-empty"

        [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, view |> element(selector) |> render())
        {stat, value}
      end)
    end

    test "before the core is set the sheet is one line, with no scales; after it, the derived numbers",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.say(),
        CreationGmStub.fill(%{"str" => "strong", "int" => "weak", "openness" => "higher"})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
      say(view, "Hello")

      assert has_element?(
               view,
               "#part-sheet-empty",
               "Your abilities take shape once you pick a people, a calling, and a past."
             )

      refute has_element?(view, "#sheet-stats, #sheet-carriage, .ms-scale-empty")
      refute has_element?(view, ".ms-slider-thumb")
      refute has_element?(view, "#sheet-points-left")

      say(
        view,
        "I am Senn, a strong human man, a warrior miner, no scholar, curious about everything."
      )

      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      sheet = TalesForge.Characters.Creation.LiveSheet.sheet(draft)
      assert shown_stats(view) == Map.new(sheet["stats"], fn {k, v} -> {k, to_string(v)} end)
      assert has_element?(view, ".ms-slider-thumb")
      refute has_element?(view, "#part-sheet-empty")
      refute has_element?(view, ".ms-scale-empty")
      assert has_element?(view, "#sheet-points-left", "Points left: ")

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
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()

      say(view, "I am Senn, a wise human man, a warrior miner.")
      wise = shown_stats(view)["WIS"]

      say(view, "On second thought, rather foolish.")
      foolish = shown_stats(view)["WIS"]
      assert String.to_integer(foolish) < String.to_integer(wise)

      say(view, "A grey cloak.")
      assert shown_stats(view)["WIS"] == foolish
    end

    test "OCEAN shows as word poles with a numbered thumb; the stronger pole is marked",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(%{"extraversion" => "lower", "conscientiousness" => "higher"})
      ])

      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
      say(view, "I am Senn, a quiet, careful human man, a warrior miner.")

      carriage = view |> element("#sheet-carriage") |> render()

      for word <-
            ["set in their ways", "curious", "careless", "careful", "private", "outgoing"] ++
              ["guarded", "trusting", "unshaken", "easily rattled"] do
        assert carriage =~ word
      end

      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      ocean = TalesForge.Characters.Creation.LiveSheet.sheet(draft)["ocean"]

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
        assert has_element?(view, "#sheet-ocean-#{trait} .ms-slider-thumb", to_string(value))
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
      html = view |> element("#sheet-stat-#{stat} .ms-slider-thumb") |> render()
      [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
      String.to_integer(value)
    end

    defp left(view) do
      html = view |> element("#sheet-points-left span") |> render()
      [_, value] = Regex.run(~r/>\s*([^<]*?)\s*</, html)
      String.to_integer(value)
    end

    defp step(view, stat, dir),
      do: view |> element("#sheet-stat-#{stat} .ms-scale-nudge-#{dir}") |> render_click()

    defp blocked?(view, stat, dir),
      do: has_element?(view, ~s(#sheet-stat-#{stat} .ms-scale-nudge-#{dir}[aria-disabled="true"]))

    # Lower CHA and raise STR to the top: `room` points move.
    defp move_to_ceiling(view) do
      room = 18 - stat_of(view, "STR")

      for _ <- 1..room do
        step(view, "CHA", "down")
        step(view, "STR", "up")
      end

      room
    end

    defp ready_view(conn, replies \\ [CreationGmStub.fill()]) do
      CreationGmStub.install(replies)
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
      say(view, "I am Senn, a human man, a warrior miner.")
      view
    end

    defp total(view), do: Enum.sum(for s <- ~w(STR DEX CON INT WIS CHA), do: stat_of(view, s))

    test "nothing to tweak before the core is set: no thumb, no steps, no points, no hint", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.say()])
      {:ok, view, _html} = live(conn, "/new/tin_valley")
      view |> element("#creation-prologue .ms-prologue-skip") |> render_click()
      say(view, "Hello")

      refute has_element?(view, "#sheet-stat-STR")
      refute has_element?(view, ".ms-scale-nudge")
      refute has_element?(view, "#sheet-slider-hint")
      refute has_element?(view, "#sheet-points-left")
      render_click(view, "stat_step", %{"stat" => "STR", "dir" => "up"})
      render_click(view, "ocean_nudge", %{"trait" => "openness", "dir" => "up"})
      render_hook(view, "slider_key", %{"kind" => "stat", "id" => "STR", "key" => "End"})
      render_hook(view, "slider_to", %{"kind" => "stat", "id" => "STR", "value" => 18})

      assert {_id, %{adjustments: %{stats: %{}, ocean: %{}}}} =
               Drafts.latest("tf-tester", "tin_valley")
    end

    test "the sheet shows the points left and the one static hint, whatever has been done", %{
      conn: conn
    } do
      view = ready_view(conn)
      hint = "Drag the marker, or tap − and +."

      assert has_element?(view, "#sheet-slider-hint", hint)
      assert has_element?(view, "#sheet-points-left", "Points left: ")
      assert left(view) >= 0

      step(view, "CHA", "down")
      step(view, "STR", "up")
      assert has_element?(view, "#sheet-slider-hint", hint)
      assert render(view) |> String.split(hint) |> length() == 2
    end

    test "a lower frees a point and a raise spends it; the draft and Begin keep it", %{conn: conn} do
      view = ready_view(conn)
      before = %{cha: stat_of(view, "CHA"), str: stat_of(view, "STR"), total: total(view)}
      points = left(view)

      step(view, "CHA", "down")
      assert stat_of(view, "CHA") == before.cha - 1
      assert left(view) == points + 1
      assert has_element?(view, "#sheet-points-hint[hidden]")
      assert total(view) == before.total - 1

      step(view, "STR", "up")
      assert stat_of(view, "STR") == before.str + 1
      assert left(view) == points
      assert total(view) == before.total

      assert {_id, %{adjustments: %{stats: %{"CHA" => -1, "STR" => 1}}}} =
               Drafts.latest("tf-tester", "tin_valley")

      "/play/" <> id = begin_tale(view)
      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["stats"]["STR"] == before.str + 1
      assert character.definition["stats"]["CHA"] == before.cha - 1
    end

    test "a raise and its way back leave nothing in the store", %{conn: conn} do
      view = ready_view(conn)
      step(view, "CHA", "down")
      step(view, "WIS", "up")
      step(view, "WIS", "down")
      step(view, "CHA", "up")

      assert {_id, %{adjustments: %{stats: %{}}}} =
               Drafts.latest("tf-tester", "tin_valley")
    end

    test "+ is blocked with no points left and above 18; − is blocked below 3", %{conn: conn} do
      view = ready_view(conn)

      # Spend every point: the + of every stat says so, and a forged raise does nothing.
      step(view, "CHA", "down")
      for _ <- 1..left(view), do: step(view, "WIS", "up")
      assert left(view) == 0
      assert blocked?(view, "STR", "up")

      assert has_element?(
               view,
               ~s(#sheet-stat-STR .ms-scale-nudge-up[aria-label*="No points left"])
             )

      assert has_element?(view, "#sheet-points-hint", "Lower a stat to free a point.")
      refute has_element?(view, "#sheet-points-hint[hidden]")

      str = stat_of(view, "STR")
      render_click(view, "stat_step", %{"stat" => "STR", "dir" => "up"})
      assert stat_of(view, "STR") == str

      # Free points and fill STR to the ceiling: the + stops at 18, whatever is left.
      for _ <- 1..(stat_of(view, "WIS") - 3), do: step(view, "WIS", "down")
      assert stat_of(view, "WIS") == 3
      assert blocked?(view, "WIS", "down")

      assert has_element?(
               view,
               ~s(#sheet-stat-WIS .ms-scale-nudge-down[aria-label*="At the end"])
             )

      render_click(view, "stat_step", %{"stat" => "WIS", "dir" => "down"})
      assert stat_of(view, "WIS") == 3

      for _ <- 1..(18 - stat_of(view, "STR")), do: step(view, "STR", "up")
      assert stat_of(view, "STR") == 18
      assert blocked?(view, "STR", "up")
      assert left(view) > 0
      render_click(view, "stat_step", %{"stat" => "STR", "dir" => "up"})
      assert stat_of(view, "STR") == 18

      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")

      assert draft.adjustments.stats["STR"] == 18 - str
    end

    test "the keys and a drag make the same steps; a value out of reach stops where it holds", %{
      conn: conn
    } do
      view = ready_view(conn)
      slider = %{"kind" => "stat", "id" => "DEX"}
      start = stat_of(view, "DEX")

      step(view, "CHA", "down")
      render_hook(view, "slider_key", Map.put(slider, "key", "ArrowUp"))
      assert stat_of(view, "DEX") == start + 1
      render_hook(view, "slider_key", Map.put(slider, "key", "ArrowLeft"))
      assert stat_of(view, "DEX") == start

      # Drag two up, but only one point is free: it stops at one.
      render_hook(view, "slider_to", Map.put(slider, "value", start + 2))
      assert stat_of(view, "DEX") == start + 1

      render_hook(view, "slider_key", Map.put(slider, "key", "Home"))
      assert stat_of(view, "DEX") == 3
      render_hook(view, "slider_to", Map.put(slider, "value", start))
      assert stat_of(view, "DEX") in start..(start + 1)

      # A drag far past the end stops where the steps still hold, never above 18.
      render_hook(view, "slider_to", Map.put(slider, "value", 999))
      assert stat_of(view, "DEX") in 3..18

      # Forged names and kinds do nothing.
      before = Drafts.latest("tf-tester", "tin_valley")
      render_hook(view, "slider_to", %{"kind" => "stat", "id" => "XXX", "value" => 9})
      render_hook(view, "slider_key", %{"kind" => "stat", "id" => "XXX", "key" => "End"})
      render_hook(view, "slider_key", %{"kind" => "nope", "id" => "DEX", "key" => "End"})
      assert Drafts.latest("tf-tester", "tin_valley") == before
    end

    test "a nudge moves the marker one step and is kept; at an end the nudge is blocked",
         %{conn: conn} do
      view = ready_view(conn)
      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      start = TalesForge.Characters.Creation.LiveSheet.sheet(draft)["ocean"]["openness"]

      view
      |> element(~s(#sheet-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments == %Net{stats: %{}, ocean: %{"openness" => 1}}

      assert TalesForge.Characters.Creation.LiveSheet.sheet(draft)["ocean"]["openness"] ==
               start + 1

      down = ~s(#sheet-ocean-openness .ms-scale-nudge-down)

      for _ <- 1..12, not has_element?(view, down <> ~s([aria-disabled="true"])) do
        view |> element(down) |> render_click()
      end

      assert has_element?(view, down <> ~s([aria-disabled="true"]))
      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      assert TalesForge.Characters.Creation.LiveSheet.sheet(draft)["ocean"]["openness"] == 1
      assert has_element?(view, "#sheet-ocean-openness .ms-slider-thumb", "1")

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

      room = move_to_ceiling(view)

      view
      |> element(~s(#sheet-ocean-openness button[aria-label="Toward curious"]))
      |> render_click()

      refute has_element?(view, "#sheet-parked")

      say(view, "I am very strong, with broad shoulders.")

      assert stat_of(view, "STR") == 18
      parked = min(2, room)
      assert has_element?(view, "#sheet-parked", "come back by themselves")
      assert has_element?(view, "#sheet-parked-0", "raise of STR")
      assert has_element?(view, "#sheet-parked-0", "STR would go above 18")

      # Nothing is deleted: the net tweaks are all still on the draft.
      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")

      assert draft.adjustments == %Net{
               stats: %{"CHA" => -room, "STR" => room},
               ocean: %{"openness" => 1}
             }

      # Discard lets one parked step go, for good.
      view |> element("#sheet-parked-0 button", "Discard") |> render_click()
      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.stats == %{"CHA" => -room, "STR" => room - 1}
      assert has_element?(view, "#sheet-parked-0") == parked > 1
      refute has_element?(view, "#sheet-parked-0", "(×#{parked})")
      assert stat_of(view, "STR") == 18

      # A forged discard of a step that is not parked does nothing.
      render_click(view, "tweak_discard", %{"kind" => "nudge", "a" => "openness", "b" => "up"})
      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.ocean == %{"openness" => 1}
    end

    test "Discard on a page that is behind checks the fresh row: a step another window already let go is not undone again",
         %{conn: conn} do
      old =
        ready_view(conn, [
          CreationGmStub.fill(),
          CreationGmStub.fill(%{"str" => "strong", "appearance" => "Broad shoulders."})
        ])

      room = move_to_ceiling(old)

      say(old, "I am very strong, with broad shoulders.")
      assert has_element?(old, "#sheet-parked-0", "STR would go above 18")
      {id, _draft} = Drafts.latest("tf-tester", "tin_valley")

      # Another window lets every parked step go; the old page still shows them.
      {:ok, new, _html} = live(conn, "/new/tin_valley/#{id}")

      for _ <- 1..min(2, room),
          do: new |> element("#sheet-parked-0 button", "Discard") |> render_click()

      refute has_element?(new, "#sheet-parked")
      {_id, left} = Drafts.latest("tf-tester", "tin_valley")

      old |> element("#sheet-parked-0 button", "Discard") |> render_click()

      # Nothing was undone a second time, and the page says so.
      {_id, after_discard} = Drafts.latest("tf-tester", "tin_valley")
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

      step(view, "CHA", "down")
      step(view, "STR", "up")
      assert stat_of(view, "STR") == before + 1

      send(gm, :release)
      render_async(view, @async_timeout)

      assert stat_of(view, "STR") == before + 1
      {_id, draft} = Drafts.latest("tf-tester", "tin_valley")
      assert draft.adjustments.stats == %{"CHA" => -1, "STR" => 1}
      assert TalesForge.Characters.Creation.Parts.value(draft.parts, "look") == "Broad shoulders."
    end

    test "a draft saved with an old swap shows the same numbers as a lower and a raise", %{
      conn: conn
    } do
      view = ready_view(conn)
      {id, draft} = Drafts.latest("tf-tester", "tin_valley")
      step(view, "CHA", "down")
      step(view, "STR", "up")
      expected = for s <- ~w(STR CHA), do: stat_of(view, s)

      # The same draft as the older page stored it.
      old = %{draft | adjustments: [{:swap, "CHA", "STR"}]}

      StoredDraft
      |> Repo.get!(id)
      |> Ecto.Changeset.change(draft: :erlang.term_to_binary(old))
      |> Repo.update!()

      {:ok, again, _html} = live(conn, "/new/tin_valley/#{id}")
      assert for(s <- ~w(STR CHA), do: stat_of(again, s)) == expected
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

    @stats ~w(STR DEX CON INT WIS CHA)
    @budget %{
      left: 0,
      raise: Map.new(@stats, &{&1, :budget}),
      lower: Map.new(@stats, &{&1, nil})
    }

    defp attr_of(html, selector, attr) do
      html |> LazyHTML.from_fragment() |> LazyHTML.query(selector) |> LazyHTML.attribute(attr)
    end

    test "everything is disabled while the tale is beginning" do
      stats =
        render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet, thinking: true)

      carriage =
        render_component(&TalesForgeWeb.CreationSheet.carriage/1, sheet: @sheet, thinking: true)

      assert length(Regex.scan(~r/<button[^>]*\sdisabled[\s>=]/, stats)) == 12
      assert length(Regex.scan(~r/<button[^>]*\sdisabled[\s>=]/, carriage)) == 10
      assert attr_of(stats, ~s([role="slider"]), "aria-disabled") == List.duplicate("true", 6)
    end

    test "a stat at the floor cannot go lower, one at the ceiling cannot go higher; both stay focusable" do
      html = render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet)

      assert attr_of(html, "#sheet-stat-DEX .ms-scale-nudge-down", "aria-disabled") == ["true"]
      assert attr_of(html, "#sheet-stat-DEX .ms-scale-nudge-up", "aria-disabled") == ["false"]
      assert attr_of(html, "#sheet-stat-STR .ms-scale-nudge-up", "aria-disabled") == ["true"]
      assert attr_of(html, "#sheet-stat-STR .ms-scale-nudge-down", "aria-disabled") == ["false"]
      refute html =~ ~r/<button[^>]*\sdisabled[\s>=]/

      carriage = render_component(&TalesForgeWeb.CreationSheet.carriage/1, sheet: @sheet)

      assert attr_of(carriage, ~s([role="slider"]), "aria-valuetext") |> Enum.at(2) ==
               "5, between private and outgoing"

      assert carriage =~ ~r/aria-label="Toward curious[^"]*"[^>]*aria-disabled="true"/
      assert carriage =~ ~r/aria-label="Toward careless[^"]*"[^>]*aria-disabled="true"/
      assert carriage =~ ~r/aria-label="Toward set in their ways"[^>]*aria-disabled="false"/
    end

    test "no points left blocks every +, says so, and the heading row shows 0" do
      html =
        render_component(&TalesForgeWeb.CreationSheetStats.stats/1,
          sheet: @sheet,
          budget: @budget
        )

      assert attr_of(html, "#sheet-stat-CON .ms-scale-nudge-up", "aria-disabled") == ["true"]

      assert attr_of(html, "#sheet-stat-CON .ms-scale-nudge-up", "aria-label") ==
               ["Toward hardy. No points left"]

      assert attr_of(html, "#sheet-stat-CON .ms-scale-nudge-down", "aria-disabled") == ["false"]
      assert html =~ "Lower a stat to free a point."

      points =
        render_component(&TalesForgeWeb.CreationSheetStats.points/1,
          sheet: @sheet,
          budget: @budget
        )

      assert points =~ "Points left: <span>0</span>"
    end

    test "over budget reads 'Points left: −N'; nothing before the core is set" do
      over = %{@budget | left: -3}

      points =
        render_component(&TalesForgeWeb.CreationSheetStats.points/1, sheet: @sheet, budget: over)

      assert points =~ "Points left: <span>−3</span>"
      assert points =~ ~s(data-left="-3")

      refute render_component(&TalesForgeWeb.CreationSheetStats.points/1,
               sheet: nil,
               budget: over
             ) =~
               "Points left"
    end

    test "each slider has a 44px thumb with the number, role=slider and a value text with the pole word" do
      html = render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet)

      assert attr_of(html, ~s([role="slider"]), "aria-valuetext") == [
               "18, rather mighty",
               "3, rather clumsy",
               "12, between delicate and hardy",
               "12, between simple and brilliant",
               "12, between rash and wise",
               "12, between awkward and charming"
             ]

      assert attr_of(html, ~s([role="slider"]), "aria-valuemin") |> Enum.uniq() == ["3"]
      assert attr_of(html, ~s([role="slider"]), "aria-valuemax") |> Enum.uniq() == ["18"]
      assert html =~ ~r/class="ms-slider-thumb"[^>]*>\s*18\s*</

      for pole <-
            ~w(slight mighty clumsy nimble delicate hardy simple brilliant rash wise awkward charming) do
        assert html =~ pole
      end

      carriage = render_component(&TalesForgeWeb.CreationSheet.carriage/1, sheet: @sheet)

      assert attr_of(carriage, ~s([role="slider"]), "aria-valuetext") |> hd() ==
               "10, rather curious"
    end

    test "each parked step is named with its reason and a 44px Discard button" do
      parked = [
        {{:raise, "STR"}, :final_high},
        {{:raise, "STR"}, :final_high},
        {{:lower, "WIS"}, :base_low},
        {{:raise, "DEX"}, :budget},
        {{:nudge, "openness", :up}, :ocean_end}
      ]

      html =
        render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet, parked: parked)

      assert html =~ "Your raise of STR (×2): STR would go above 18."

      assert html =~
               "Your lower of WIS: WIS would go below 3 before the people&#39;s bonus."

      assert html =~ "Your raise of DEX: no points left."
      assert html =~ "Your nudge toward curious: the scale ends there."
      assert length(Regex.scan(~r/phx-click="tweak_discard"/, html)) == 4

      refute render_component(&TalesForgeWeb.CreationSheetStats.stats/1, sheet: @sheet) =~
               "sheet-parked"
    end
  end
end
