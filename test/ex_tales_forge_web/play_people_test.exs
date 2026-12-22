defmodule TalesForgeWeb.PlayPeopleTest do
  @moduledoc """
  The Present list of Visuals. A person has an initials seal, or a portrait
  only when its URL is from our own content (absolute https or a /-relative path).
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias TalesForgeWeb.PlayPeople

  defp person(url, name \\ "Brenna Holt") do
    %{
      id: "innkeep",
      name: name,
      role: "innkeep",
      concern_priority: 2,
      portrait_url: url,
      wounds_label: nil,
      known?: true
    }
  end

  defp html(url) do
    render_component(&PlayPeople.present_people/1, people: [person(url)])
  end

  test "no portrait: a seal with the initials, hidden from screen readers" do
    html = html(nil)

    assert html =~ "data-ms-avatar"
    assert html =~ ~r/<span[^>]*aria-hidden="true"[^>]*>\s*BH\s*<\/span>/
    refute html =~ "<img"
    assert html =~ "Brenna Holt"
  end

  test "an https URL and a /-relative path are images with a fixed size" do
    for url <- ["https://cdn.example.test/p/brenna.png", "/images/brenna.png"] do
      html = html(url)

      assert html =~ ~s(src="#{url}")
      assert html =~ ~s(alt="Brenna Holt")
      assert html =~ ~s(width="40")
      assert html =~ ~s(height="40")
      assert html =~ ~s(loading="lazy")
      assert html =~ ~s(decoding="async")
      refute html =~ "aria-hidden"
    end
  end

  test "a bad URL gives the seal and never an image" do
    bad = [
      "javascript:alert(1)",
      "http://example.test/b.png",
      "//evil.test/b.png",
      "/\\evil.test/b.png",
      "data:image/png;base64,AAAA",
      "https://",
      "https:///b.png",
      "https://user@evil.test/b.png",
      "ftp://example.test/b.png",
      "b.png",
      "",
      "/ b.png"
    ]

    for url <- bad do
      html = html(url)
      refute html =~ "<img", "#{inspect(url)} must not be an image"
      assert html =~ "BH", "#{inspect(url)} must give the seal"
      assert html =~ ~s(aria-hidden="true")
    end
  end

  test "initials: two at most, and a question mark without a name" do
    assert PlayPeople.npc_initials("Aurelia Marguerite Cruz") == "AM"
    assert PlayPeople.npc_initials("rusk") == "R"
    assert PlayPeople.npc_initials(nil) == "?"
  end

  # #1029: a stranger shows the appearance, a "?" seal and no occupation.
  describe "a stranger" do
    @looks "A stout woman in her forties behind the bar, rolled sleeves dusted with flour."

    defp stranger,
      do: %{person(nil, @looks) | id: "person_8", role: nil, known?: false}

    test "shows a ? seal, the appearance and no role line" do
      html = render_component(&PlayPeople.present_people/1, people: [stranger()])

      assert html =~ ~r/<span[^>]*aria-hidden="true"[^>]*>\s*\?\s*<\/span>/
      refute html =~ ~r/>\s*AS\s*</
      assert html =~ "rolled sleeves dusted with flour"
      refute html =~ "innkeep"
    end

    test "a known person next to a stranger keeps the name, the role and the initials" do
      html = render_component(&PlayPeople.present_people/1, people: [stranger(), person(nil)])

      assert html =~ "Brenna Holt"
      assert html =~ ~r/<span[^>]*aria-hidden="true"[^>]*>\s*BH\s*<\/span>/
      assert length(Regex.scan(~r/>\s*Innkeep\s*</, html)) == 1
    end
  end

  # #1016: a mood tag shows only when the people present differ in it.
  describe "mood tags" do
    defp people(priorities) do
      for {priority, n} <- Enum.with_index(priorities),
          do: %{person(nil, "Person #{n}") | id: "p#{n}", concern_priority: priority}
    end

    defp tagged(priorities) do
      html = render_component(&PlayPeople.present_people/1, people: people(priorities))
      length(Regex.scan(~r/Innkeep<span> · troubled<\/span>/, html))
    end

    test "all troubled: no one gets the tag" do
      assert tagged([9, 8, 9]) == 0
    end

    test "all calm: no tag" do
      assert tagged([2, 3]) == 0
    end

    test "the moods differ: the troubled person gets the tag" do
      assert tagged([9, 2, 3]) == 1
    end
  end

  test "humanizes raw snake_case roles in the Present panel (#1169)" do
    steward = %{person(nil, "Osric Vane") | id: "osric", role: "guild_steward"}
    html = render_component(&PlayPeople.present_people/1, people: [steward])

    assert html =~ "Guild steward"
    refute html =~ "guild_steward"
  end
end
