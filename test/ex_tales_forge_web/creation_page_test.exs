defmodule TalesForgeWeb.CreationPageTest do
  @moduledoc """
  The creation page of direction A at `/new/:adventure`: in-place edits,
  the pickers (sex and people as words, calling and past as rows that fold),
  Begin only once ready, the checklist at the end of the page, and the phone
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
    view |> element("##{id}-edit") |> render_click()
    view |> form("##{id}-form", %{"text" => text}) |> render_submit()
  end

  # A pick, as the player makes it: the radio of `id` in the picker of `key`.
  defp pick(view, key, id), do: view |> element("#part-#{key}-pick-#{id}") |> render_click()

  # Clears a picked part (no control does this now; the event still does).
  defp clear(view, key), do: render_click(view, "save_part", %{"key" => key, "text" => ""})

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

      assert ids(view, "#creation .ms-creation-page > *, #creation .ms-creation-side > *") ==
               ["creation-parts", "creation-margin", "creation-foot"]

      # In the dock: the latest GM line, the line to the GM, and Begin's status region.
      assert ids(view, "#creation-foot > *") ==
               ["creation-latest", "creation-form", "creation-begin-wrap"]

      # The checklist ends the page.
      assert List.last(ids(view, "#creation-parts > *")) == "creation-checklist"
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
    test "is absent while something is needed (the checklist says what), then shown", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.fill()])
      view = talk(conn)

      refute has_element?(view, "#creation-begin")
      assert has_element?(view, "#creation-needed", "Still needed")
      assert has_element?(view, "#creation-begin-wrap[role=status]")

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#creation-needed a")
             |> LazyHTML.attribute("href") ==
               ~w(#part-name #part-sex #part-people #part-class #part-origin)

      say(view, "I am Senn, a human warrior miner.")
      refute has_element?(view, "#creation-begin")
      assert has_element?(view, ~s(#creation-needed a[href="#part-sex"]), "a sex")

      pick(view, "sex", "male")
      assert has_element?(view, "#creation-begin:not([disabled])", "Begin the tale")
      refute has_element?(view, "#creation-needed")
      assert has_element?(view, "#creation-begin-note", "Nothing more is needed.")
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
      refute has_element?(view, "#part-look-by")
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
      pick(view, "origin", "miner")
      assert has_element?(view, ~s(#part-origin [aria-checked="true"]), "Miner")
      refute has_element?(view, "#part-origin-by")
    end

    test "the first line is a quote with no label, and only the GM's values are marked", %{
      conn: conn
    } do
      CreationGmStub.install([CreationGmStub.fill(%{"appearance" => "A green cloak."})])
      view = talk(conn)
      say(view, "I am Senn, a human warrior miner.")

      assert has_element?(view, "#part-first-line q", "I am Senn, a human warrior miner.")
      refute has_element?(view, "#part-first-line", "In your words")
      assert has_element?(view, "#part-look-by", "GM's suggestion")
      assert has_element?(view, "#part-look-edit[aria-describedby=part-look-by]")

      edit(view, "part-name", "Senn")
      refute has_element?(view, "#part-name-by")
      refute has_element?(view, "#part-name-edit[aria-describedby]")
      refute render(view) =~ "your words"
      refute render(view) =~ "your change"
    end

    test "the cross closes the field and changes nothing", %{conn: conn} do
      view = talk(conn)
      view |> element("#part-name-edit") |> render_click()
      assert has_element?(view, "#part-name-form")
      refute has_element?(view, "#part-name-form button", "Save")
      refute has_element?(view, "#part-name-form button", "Cancel")
      view |> element("#part-name-cancel") |> render_click()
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
      refute has_element?(view, "#part-look-edit[disabled]")
      edit(view, "part-look", "Tall, with a scar.")
      assert has_element?(view, "#part-look-value", "Tall, with a scar.")

      send(gm, :release)
      render_async(view)

      assert has_element?(view, "#part-look-value", "Tall, with a scar.")
      refute has_element?(view, "#part-look-by")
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

  describe "the pickers, clearing and the struck value" do
    test "sex and people are words, calling and past are rows; no pill chips; picks make the core",
         %{conn: conn} do
      view = talk(conn)
      refute has_element?(view, ".ms-chip")
      assert length(ids(view, ~s(#part-sex [role="radiogroup"] [role="radio"]))) == 2
      assert length(ids(view, ~s(#part-people [role="radiogroup"] .ms-word))) == 5
      assert length(ids(view, ~s(#part-class [role="radiogroup"] .ms-row))) == 7
      assert length(ids(view, ~s(#part-origin [role="radiogroup"] .ms-row))) == 15
      assert has_element?(view, "#part-class", "What you are now.")
      assert has_element?(view, "#part-origin", "What you did before the road.")
      assert has_element?(view, "#part-class-pick-none", "No calling")

      # No Gnome, and none of the pickers has a Change button.
      refute has_element?(view, "#part-people", "Gnome")
      refute has_element?(view, "#part-sex-edit, #part-people-edit, #part-class-edit")

      # Nothing chosen: the first radio of each group takes the Tab stop.
      assert ids(view, ~s(#part-people [role="radio"][tabindex="0"])) == [
               "part-people-pick-human"
             ]

      pick(view, "people", "dwarf")
      pick(view, "class", "none")
      pick(view, "origin", "miner")
      edit(view, "part-name", "Brin")
      pick(view, "sex", "female")

      assert has_element?(view, ~s(#part-people [aria-checked="true"]), "Dwarf")

      assert ids(view, ~s(#part-people [role="radio"][tabindex="0"])) == [
               "part-people-pick-dwarf"
             ]

      assert has_element?(view, "#part-people-blurb")
      assert has_element?(view, ~s(#part-class [aria-checked="true"]), "No calling")
      refute has_element?(view, "#part-origin-by")
      assert has_element?(view, "#creation-begin:not([disabled])")

      {_id, draft} = CharacterDrafts.latest("tf-tester", "tin_valley")
      assert %Part{value: "none", set_by: :player} = draft.parts["class"]
    end

    test "a chosen calling folds the list to its row; change opens it, a pick folds it again",
         %{conn: conn} do
      view = talk(conn)
      assert has_element?(view, "#part-class-fold[hidden]")
      refute has_element?(view, "#part-class-group[hidden]")

      pick(view, "class", "ranger")
      assert has_element?(view, "#part-class-group[hidden]")

      assert has_element?(
               view,
               ~s{#part-class-fold[aria-expanded="false"]:not([hidden])},
               "Ranger"
             )

      assert has_element?(view, "#part-class-fold", "change")

      view |> element("#part-class-fold") |> render_click()
      refute has_element?(view, "#part-class-group[hidden]")
      assert has_element?(view, "#part-class-fold[hidden]")
      # Only the chosen row has its blurb.
      assert length(ids(view, "#part-class-group .ms-row")) == 7

      assert view
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#part-class-group .ms-row-blurb")
             |> Enum.count() == 1

      pick(view, "class", "thief")
      assert has_element?(view, "#part-class-group[hidden]")
      assert has_element?(view, "#part-class-fold", "Thief")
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

      clear(view, "origin")
      refute has_element?(view, ~s(#part-origin [aria-checked="true"]))
      assert has_element?(view, "#part-origin-struck", "Miner")
      assert has_element?(view, "#part-origin-pick-miner")
      refute has_element?(view, "#creation-begin")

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
    test "Begin waits for it, the checklist links to it, a word sets it and the heading follows",
         %{conn: conn} do
      CreationGmStub.install([CreationGmStub.fill(%{"personality" => "Wary."})])
      view = talk(conn)

      assert has_element?(view, "#part-carry", "Bearing")
      refute has_element?(view, ~s(#part-sex [aria-checked="true"]))
      assert has_element?(view, ~s(#part-sex [role="radio"][aria-checked="false"]), "Male")
      assert has_element?(view, ~s(#part-sex [role="radio"][aria-checked="false"]), "Female")
      refute has_element?(view, "#part-sex", "they/them")

      say(view, "I am Senn, a human warrior miner.")
      assert_patch(view)
      refute has_element?(view, "#creation-begin")
      assert has_element?(view, ~s(#creation-needed a[href="#part-sex"]), "a sex")

      pick(view, "sex", "female")
      assert has_element?(view, ~s(#part-sex [aria-checked="true"]), "Female")
      assert has_element?(view, "#part-carry", "How Senn carries herself")
      # The words stay, so the player can change it.
      assert has_element?(view, "#part-sex-pick-male")
      refute has_element?(view, "#creation-begin[disabled]")

      view |> element("#creation-begin") |> render_click()
      {"/play/" <> id, _flash} = await_play(view)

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
      assert has_element?(view, ~s(#creation-needed a[href="#part-sex"]), "a sex")

      say(view, "I'm a young man.")
      assert has_element?(view, ~s(#part-sex [aria-checked="true"]), "Male")
      refute has_element?(view, "#part-sex-by")
      assert has_element?(view, "#part-carry", "How Senn carries himself")
      refute has_element?(view, "#creation-begin[disabled]")
    end

    test "the other word changes it; clearing it blocks Begin", %{
      conn: conn
    } do
      view = talk(conn)
      say(view, "I am Senn, a human woman, a warrior and a miner.")
      assert has_element?(view, ~s(#part-sex [aria-checked="true"]), "Female")

      pick(view, "sex", "male")
      assert has_element?(view, ~s(#part-sex [aria-checked="true"]), "Male")

      clear(view, "sex")
      refute has_element?(view, ~s(#part-sex [aria-checked="true"]))
      refute has_element?(view, "#creation-begin")
      assert has_element?(view, ~s(#creation-needed a[href="#part-sex"]), "a sex")
    end
  end
end
