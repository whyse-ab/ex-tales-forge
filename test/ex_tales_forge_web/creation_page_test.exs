defmodule TalesForgeWeb.CreationPageTest do
  @moduledoc """
  The creation page of direction A at `/new/:adventure`: in-place edits,
  the Male and Female chips, Begin always shown, and the phone
  (390x844) and laptop (1280) structure the CSS contract in
  `TalesForgeWeb.ManuscriptCssTest` lays out. No model is called.
  """
  # The scripted GM keeps its replies in :persistent_term, so not async.
  use TalesForgeWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias TalesForge.CharacterCreation.Parts
  alias TalesForge.CharacterCreation.Parts.Part
  alias TalesForge.CharacterDrafts
  alias TalesForge.CreationGmStub
  alias TalesForge.Repo
  alias TalesForge.Schemas.GameCharacter

  setup %{conn: conn}, do: {:ok, conn: log_in_admin(conn)}

  defp talk(conn) do
    {:ok, view, _html} = live(conn, "/new/tin_valley")
    render_click(element(view, "#creation-prologue button"))
    view
  end

  defp say(view, text) do
    view |> form("#creation-form", %{"line" => text}) |> render_submit()
    render_async(view)
  end

  defp edit(view, id, text) do
    view |> element("##{id}-change") |> render_click()
    view |> form("##{id}-form", %{"text" => text}) |> render_submit()
  end

  defp ids(view, selector) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.attribute("id")
  end

  describe "the phone and laptop structure" do
    test "one column in reading order: the page, the talk, then the pinned foot", %{conn: conn} do
      view = talk(conn)

      assert ids(view, "#creation .ms-creation-page > *") ==
               ["creation-parts", "creation-margin", "creation-foot"]

      # In the foot: the latest GM line (a box of fixed height), the quill, Begin, its note.
      assert ids(view, "#creation-foot > *") ==
               ["creation-latest", "creation-form", "creation-begin", "creation-begin-note"]
    end

    test "the latest GM line stays in its box while the GM thinks and when it answers", %{
      conn: conn
    } do
      CreationGmStub.install([{:hold, CreationGmStub.say("Which road did you come by?")}])
      view = talk(conn)
      assert has_element?(view, "#creation-latest .ms-creation-latest-line", "Who will you be?")

      view |> form("#creation-form", %{"line" => "A miner."}) |> render_submit()
      assert_receive {:creation_gm_held, gm}
      assert has_element?(view, "#creation-latest #creation-thinking")

      send(gm, :release)
      render_async(view)
      refute has_element?(view, "#creation-thinking")
      assert has_element?(view, "#creation-latest .ms-creation-latest-line", "Which road")
    end
  end

  describe "Begin" do
    test "is always shown; disabled with what is still needed, then enabled", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill()])
      view = talk(conn)

      assert has_element?(view, "#creation-begin[disabled]", "Begin the tale")
      assert has_element?(view, "#creation-begin-note", "Still needed")

      say(view, "I am Senn, a human warrior miner.")
      assert has_element?(view, "#creation-begin[disabled]")
      assert has_element?(view, "#creation-begin-note", "Still needed: a sex.")

      view |> element("#part-sex .ms-chip", "Male") |> render_click()
      assert has_element?(view, "#creation-begin:not([disabled])")
      assert has_element?(view, "#creation-begin-note", "Only this ends it.")
    end
  end

  describe "in-place edits" do
    test "the player changes the Look in place; it is theirs, kept, and the GM never replaces it",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(%{"appearance" => "A green cloak."}),
        CreationGmStub.fill(%{"appearance" => "A red hood."})
      ])

      view = talk(conn)
      say(view, "I am Senn, a human warrior miner.")
      assert has_element?(view, "#part-look-by", "GM's suggestion")

      edit(view, "part-look", "Tall, with\na scar.")
      assert has_element?(view, "#part-look-value", "Tall, with a scar.")
      assert has_element?(view, "#part-look-by", "your words")
      refute has_element?(view, "#part-look-form")

      say(view, "I hum while I work.")
      assert has_element?(view, "#part-look-value", "Tall, with a scar.")

      {id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert %Part{value: "Tall, with a scar.", set_by: :player} = draft.parts["look"]

      # A reload shows the same page.
      {:ok, view, _html} = live(conn, "/new/tin_valley/#{id}")
      assert has_element?(view, "#part-look-value", "Tall, with a scar.")
    end

    test "the Look is cut to 300 characters", %{conn: conn} do
      view = talk(conn)
      edit(view, "part-look", String.duplicate("a", 400))

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert String.length(Parts.value(draft.parts, "look")) == 300
    end

    test "people, calling and past are picked from the adventure's own list", %{conn: conn} do
      view = talk(conn)
      edit(view, "part-origin", "miner")
      assert has_element?(view, "#part-origin-value", "Miner")
      assert has_element?(view, "#part-origin-by", "your words")
    end

    test "Cancel closes the form and changes nothing", %{conn: conn} do
      view = talk(conn)
      view |> element("#part-name-change") |> render_click()
      assert has_element?(view, "#part-name-form")
      view |> element("#part-name-form button", "Cancel") |> render_click()
      refute has_element?(view, "#part-name-form")
      assert has_element?(view, "#part-title", "Not yet named")
    end

    test "while the GM thinks, replacing a GM part is kept, and so is the declined value",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(%{"appearance" => "A green cloak."}),
        {:hold, CreationGmStub.fill(%{"appearance" => "A red hood.", "personality" => "Wary."})}
      ])

      view = talk(conn)
      say(view, "I am Senn, a human warrior miner.")
      assert has_element?(view, "#part-look-value", "A green cloak.")

      view
      |> form("#creation-form", %{"line" => "I hum while I work."})
      |> render_submit()

      assert_receive {:creation_gm_held, gm}
      refute has_element?(view, "#part-look-change[disabled]")
      edit(view, "part-look", "Tall, with a scar.")
      assert has_element?(view, "#part-look-value", "Tall, with a scar.")

      send(gm, :release)
      render_async(view)

      assert has_element?(view, "#part-look-value", "Tall, with a scar.")
      assert has_element?(view, "#part-look-by", "your words")
      assert has_element?(view, "#part-carry-value", "Wary.")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert %Part{value: "Tall, with a scar.", set_by: :player} = draft.parts["look"]
      assert Parts.value(draft.parts, "carry") == "Wary."
      assert draft.declined == %{"look" => ["A green cloak."]}
    end

    test "while the GM thinks, clearing a GM part is kept, and so is the declined value",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(%{"appearance" => "A green cloak."}),
        {:hold, CreationGmStub.fill(%{"appearance" => "A red hood.", "personality" => "Wary."})}
      ])

      view = talk(conn)
      say(view, "I am Senn, a human warrior miner.")
      assert has_element?(view, "#part-look-value", "A green cloak.")

      view
      |> form("#creation-form", %{"line" => "I hum while I work."})
      |> render_submit()

      assert_receive {:creation_gm_held, gm}
      edit(view, "part-look", "")
      assert has_element?(view, "#part-look-value", "Not yet set")

      send(gm, :release)
      render_async(view)

      assert has_element?(view, "#part-look-value", "Not yet set")
      refute has_element?(view, "#part-look-by")
      assert has_element?(view, "#part-carry-value", "Wary.")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      refute Map.has_key?(draft.parts, "look")
      assert Parts.value(draft.parts, "carry") == "Wary."
      assert draft.declined == %{"look" => ["A green cloak."]}
    end
  end

  describe "canon chips, clearing and the struck value" do
    test "people, calling and past have chips until the player sets them; chips make the core",
         %{conn: conn} do
      view = talk(conn)
      assert length(ids(view, "#part-people .ms-chip")) == 6
      assert length(ids(view, "#part-class .ms-chip")) == 7
      assert length(ids(view, "#part-origin .ms-chip")) == 12

      view |> element("#part-people-chip-dwarf") |> render_click()
      view |> element("#part-class-chip-none") |> render_click()
      view |> element("#part-origin-chip-miner") |> render_click()
      edit(view, "part-name", "Brin")
      view |> element("#part-sex .ms-chip", "Female") |> render_click()

      assert has_element?(view, "#part-people-value", "Dwarf")
      assert has_element?(view, "#part-class-value", "No class")
      assert has_element?(view, "#part-origin-by", "your words")
      assert ids(view, "#part-people .ms-chip, #part-class .ms-chip, #part-origin .ms-chip") == []
      assert has_element?(view, "#creation-begin:not([disabled])")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert %Part{value: "none", set_by: :player} = draft.parts["class"]
    end

    test "a blank save clears a part; the old value is struck through until the GM's next line",
         %{conn: conn} do
      CreationGmStub.install([
        CreationGmStub.fill(%{"appearance" => "A green cloak."}),
        CreationGmStub.fill(%{"appearance" => "A green cloak.", "personality" => "Wary."})
      ])

      view = talk(conn)
      say(view, "I am Senn, a human warrior miner.")
      assert has_element?(view, "#part-look-value", "A green cloak.")

      edit(view, "part-look", "")
      assert has_element?(view, "#part-look-value[data-empty=true]", "Not yet set")
      assert has_element?(view, "#part-look-struck s", "A green cloak.")
      refute has_element?(view, "#part-look-by")

      edit(view, "part-origin", "")
      assert has_element?(view, "#part-origin-value", "Not yet set")
      assert has_element?(view, "#part-origin-struck", "Miner")
      assert has_element?(view, "#part-origin-chip-miner")
      assert has_element?(view, "#creation-begin[disabled]")

      # The GM's next line: the struck values go, and the declined look is not written again.
      say(view, "I hum while I work.")
      refute has_element?(view, ".ms-part-struck")
      assert has_element?(view, "#part-look-value", "Not yet set")
      assert has_element?(view, "#part-carry-value", "Wary.")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      refute Map.has_key?(draft.parts, "look") or Map.has_key?(draft.parts, "origin")
      assert draft.declined == %{"look" => ["A green cloak."]}
    end

    test "a value changed and changed back is not struck", %{conn: conn} do
      view = talk(conn)
      edit(view, "part-name", "Brin")
      edit(view, "part-name", "Tam")
      assert has_element?(view, "#part-name-struck", "Brin")
      edit(view, "part-name", "Brin")
      refute has_element?(view, "#part-name-struck")
    end
  end

  describe "sex" do
    test "Begin waits for it, the hint points at the chips, a chip sets it and the heading follows",
         %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill(%{"personality" => "Wary."})])
      view = talk(conn)

      assert has_element?(view, "#part-carry", "How they carry themselves")
      assert has_element?(view, "#part-sex-value", "Not yet set")
      assert has_element?(view, "#part-sex .ms-chip", "Male")
      assert has_element?(view, "#part-sex .ms-chip", "Female")
      refute has_element?(view, "#part-sex .ms-chip", "they/them")

      say(view, "I am Senn, a human warrior miner.")
      assert_patch(view)
      assert has_element?(view, "#creation-begin[disabled]")
      assert has_element?(view, "#creation-begin-note", "Still needed: a sex.")
      assert has_element?(view, "#creation-begin-note", "Choose Male or Female under Sex.")

      view |> element("#part-sex .ms-chip", "Female") |> render_click()
      assert has_element?(view, "#part-sex-value", "Female")
      assert has_element?(view, "#part-carry", "How she carries herself")
      refute has_element?(view, "#part-sex .ms-chip")
      assert has_element?(view, "#part-sex-change", "Change")
      refute has_element?(view, "#creation-begin[disabled]")

      view |> element("#creation-begin") |> render_click()
      {"/play/" <> id, _flash} = assert_redirect(view, 1000)

      character = Repo.get_by!(GameCharacter, game_session_id: id, controller: "player")
      assert character.definition["sex"] == "female"
      refute Map.has_key?(character.definition, "pronouns")
      assert character.definition["personality"] == "Wary."
    end

    test "a self-description in a line sets it; a bare he does not", %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill(), CreationGmStub.fill()])
      view = talk(conn)
      say(view, "He is Senn, a human warrior miner.")
      refute has_element?(view, "#part-sex-by")
      assert has_element?(view, "#creation-begin-note", "Choose Male or Female under Sex.")

      say(view, "I'm a young man.")
      assert has_element?(view, "#part-sex-value", "Male")
      assert has_element?(view, "#part-sex-by", "your words")
      assert has_element?(view, "#part-carry", "How he carries himself")
      refute has_element?(view, "#creation-begin[disabled]")
    end

    test "Change offers male, female and not set; not set clears it and blocks Begin", %{
      conn: conn
    } do
      view = talk(conn)
      say(view, "I am Senn, a human woman, a warrior and a miner.")
      assert has_element?(view, "#part-sex-value", "Female")

      edit(view, "part-sex", "male")
      assert has_element?(view, "#part-sex-value", "Male")

      edit(view, "part-sex", "")
      assert has_element?(view, "#part-sex-value", "Not yet set")
      assert has_element?(view, "#creation-begin[disabled]")
      assert has_element?(view, "#creation-begin-note", "Choose Male or Female under Sex.")
    end
  end
end
