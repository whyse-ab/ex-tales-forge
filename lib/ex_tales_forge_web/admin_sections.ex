defmodule TalesForgeWeb.AdminSections do
  @moduledoc """
  The admin area grouped by purpose (decision 2026-10-10): the one list that
  both the admin nav (the `nav` component in `Layouts.admin`) and the admin
  home's cards (`TalesForgeWeb.AdminLive.DashboardLive`) are drawn from.

  - **Team**: the team presentation.
  - **Play and test**: playtest runs and what they measure (personas, Jev's
    scoring, character changes), and the game sessions.
  - **Operate**: costs and Jev intent latency, telemetry, health, logs.
  - **Develop**: the code docs.

  Each item is a page or a place on a page. `nav: true` items are also in the
  nav; the home lists them all. Every item links to a page on the app you
  are on (decision 0084).
  """

  @typedoc "A section's id."
  @type id :: :team | :play | :operate | :develop

  @typedoc """
  One link. `key` is the `active` name a page passes to `Layouts.admin`
  (marks it in the nav); `kind` is `:live` (a LiveView in the `:admin` live
  session, `navigate`), `:page` (a full page load: another live session or a
  controller) or `:external` (another site, new tab).
  """
  @type item :: %{
          required(:label) => String.t(),
          required(:path) => String.t(),
          required(:kind) => :live | :page | :external,
          optional(:key) => String.t(),
          optional(:fragment) => String.t(),
          optional(:nav) => boolean()
        }

  @typedoc "A section: a card on the home, a group in the nav."
  @type section :: %{id: id(), title: String.t(), line: String.t(), items: [item()]}

  @sections [
    %{
      id: :team,
      title: "Team",
      line: "Who we are.",
      items: [
        %{
          label: "Presentation",
          path: "/admin/team/presentation",
          kind: :page,
          key: "team_presentation",
          nav: true
        }
      ]
    },
    %{
      id: :play,
      title: "Play and test",
      line: "Bot playtests, how they scored, and the games themselves.",
      items: [
        %{
          label: "Playtest runs",
          path: "/admin/play/runs",
          kind: :page,
          key: "playtest",
          nav: true
        },
        %{
          label: "Character changes",
          path: "/admin/play/runs",
          fragment: "batch-character-changes",
          kind: :page
        },
        %{
          label: "Game sessions",
          path: "/admin/play/sessions",
          kind: :live,
          key: "sessions",
          nav: true
        },
        %{
          label: "Players and waitlist",
          path: "/admin/play/players",
          kind: :live,
          key: "players",
          nav: true
        }
      ]
    },
    %{
      id: :operate,
      title: "Operate",
      line: "What it costs, how it runs, and what is deployed where.",
      items: [
        %{label: "Costs", path: "/admin/operate/costs", kind: :live, key: "costs", nav: true},
        %{
          label: "Jev intent latency",
          path: "/admin/operate/costs",
          fragment: "costs-intent-latency",
          kind: :live
        },
        %{
          label: "Telemetry and AI calls",
          path: "/admin/operate/telemetry",
          kind: :page,
          key: "oban",
          nav: true
        },
        %{
          label: "Code heat map",
          path: "/admin/operate/code-heat",
          kind: :live,
          key: "code_heat",
          nav: true
        },
        %{label: "Health check", path: "/health", kind: :page},
        %{
          label: "Logs (production)",
          path: "https://fly.io/apps/tales-forge/monitoring",
          kind: :external
        },
        %{
          label: "Logs (playtest)",
          path: "https://fly.io/apps/tales-forge-playtest/monitoring",
          kind: :external
        }
      ]
    },
    %{
      id: :develop,
      title: "Develop",
      line: "How the code is built.",
      items: [
        %{
          label: "Code docs",
          path: "/admin/code-docs/",
          kind: :page,
          key: "code_docs",
          nav: true
        }
      ]
    }
  ]

  @doc """
  Every section, in order.

      iex> TalesForgeWeb.AdminSections.sections() |> Enum.map(& &1.title)
      ["Team", "Play and test", "Operate", "Develop"]
  """
  @spec sections() :: [section()]
  def sections, do: @sections

  @doc """
  The section a page belongs to, from the `active` name it passes to
  `Layouts.admin`, or nil (the home).

      iex> TalesForgeWeb.AdminSections.section_of("costs").title
      "Operate"
      iex> TalesForgeWeb.AdminSections.section_of("dashboard")
      nil
  """
  @spec section_of(String.t() | nil) :: section() | nil
  def section_of(key) do
    Enum.find(@sections, fn section -> Enum.any?(section.items, &(&1[:key] == key)) end)
  end

  @typedoc "One breadcrumb: its label and link (nil for the page being shown)."
  @type crumb :: {String.t(), String.t() | nil}

  @doc """
  The breadcrumbs of an admin page, Admin > Section > Page, from the `active`
  name it passes to `Layouts.admin` and, optionally, the name of the page
  itself (`page`, e.g. one decision's title). The last crumb has no link.
  Pages without a section (the home) get just "Admin". `Layouts.admin` draws
  them on every admin page.

      iex> TalesForgeWeb.AdminSections.breadcrumbs("dashboard")
      [{"Admin", nil}]
      iex> TalesForgeWeb.AdminSections.breadcrumbs("costs")
      [{"Admin", "/admin"}, {"Operate", "/admin#section-operate"}, {"Costs", nil}]
      iex> TalesForgeWeb.AdminSections.breadcrumbs("playtest", "Paul, Tin Valley")
      [{"Admin", "/admin"}, {"Play and test", "/admin#section-play"}, {"Playtest runs", "/admin/play/runs"}, {"Paul, Tin Valley", nil}]
      iex> TalesForgeWeb.AdminSections.breadcrumbs("unknown", "Some page")
      [{"Admin", "/admin"}, {"Some page", nil}]
  """
  @spec breadcrumbs(String.t() | nil, String.t() | nil) :: [crumb()]
  def breadcrumbs(active, page \\ nil) do
    case {section_of(active), page} do
      {nil, nil} ->
        [{"Admin", nil}]

      {nil, title} ->
        [{"Admin", "/admin"}, {title, nil}]

      {section, title} ->
        item = Enum.find(section.items, &(&1[:key] == active))
        label = crumb_label(item.label)
        trail = [{"Admin", "/admin"}, {section.title, "/admin#section-#{section.id}"}]

        if title in [nil, label],
          do: trail ++ [{label, nil}],
          else: trail ++ [{label, href(item)}, {title, nil}]
    end
  end

  # A nav label without its "(page)" / "↗" markers, for the breadcrumbs.
  defp crumb_label(label),
    do: label |> String.replace(~r/\s*\([^)]*\)|\s*↗/u, "") |> String.trim()

  @doc """
  The URL of `item`: its path, and `#fragment` when it has one.

      iex> TalesForgeWeb.AdminSections.href(%{label: "Costs", path: "/admin/operate/costs", kind: :live, fragment: "x"})
      "/admin/operate/costs#x"
  """
  @spec href(item()) :: String.t()
  def href(%{fragment: fragment} = item), do: item.path <> "#" <> fragment
  def href(item), do: item.path

  @doc """
  The link text of `item`: its label, then "↗" for a link to another site.

      iex> logs = %{label: "Logs (playtest)", path: "https://fly.io/apps/tales-forge-playtest/monitoring", kind: :external}
      iex> TalesForgeWeb.AdminSections.link_label(logs)
      "Logs (playtest) ↗"
      iex> TalesForgeWeb.AdminSections.link_label(%{label: "Playtest runs", path: "/admin/play/runs", kind: :page})
      "Playtest runs"
  """
  @spec link_label(item()) :: String.t()
  def link_label(%{kind: :external} = item), do: item.label <> " ↗"
  def link_label(item), do: item.label
end
