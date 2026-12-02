defmodule TalesForgeWeb.PlayPeopleTest do
  @moduledoc """
  The Present list of Visuals. Off, an avatar is what it always was. With the
  Living Manuscript skin on, a person has an initials seal, or a portrait only
  when its URL is from our own content (absolute https or a /-relative path).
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
      wounds_label: nil
    }
  end

  defp html(url, on?) do
    render_component(&PlayPeople.present_people/1, people: [person(url)], ui_manuscript: on?)
  end

  describe "skin off" do
    test "no portrait: the plain initials, no skin hooks" do
      html = html(nil, false)

      assert html =~ "BH"
      refute html =~ "<img"
      refute html =~ "data-ms-avatar"
      refute html =~ "aria-hidden"
    end

    test "any portrait URL is shown as before, with no new attributes" do
      html = html("http://example.test/b.png", false)

      assert html =~ ~s(src="http://example.test/b.png")
      assert html =~ ~s(alt="Brenna Holt")
      refute html =~ "loading="
      refute html =~ "decoding="
      refute html =~ "width="
    end
  end

  describe "skin on" do
    test "no portrait: a seal with the initials, hidden from screen readers" do
      html = html(nil, true)

      assert html =~ "data-ms-avatar"
      assert html =~ ~r/<span[^>]*aria-hidden="true"[^>]*>\s*BH\s*<\/span>/
      refute html =~ "<img"
      assert html =~ "Brenna Holt"
    end

    test "an https URL and a /-relative path are images with a fixed size" do
      for url <- ["https://cdn.example.test/p/brenna.png", "/images/brenna.png"] do
        html = html(url, true)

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
        html = html(url, true)
        refute html =~ "<img", "#{inspect(url)} must not be an image"
        assert html =~ "BH", "#{inspect(url)} must give the seal"
        assert html =~ ~s(aria-hidden="true")
      end
    end
  end

  test "initials: two at most, and a question mark without a name" do
    assert PlayPeople.npc_initials("Aurelia Marguerite Cruz") == "AM"
    assert PlayPeople.npc_initials("rusk") == "R"
    assert PlayPeople.npc_initials(nil) == "?"
  end
end
