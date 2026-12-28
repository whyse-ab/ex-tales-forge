defmodule TalesForgeWeb.AdminLive.ConversationLive.RoundPanel do
  @moduledoc false

  use TalesForgeWeb, :html

  alias TalesForge.Ops.Conversations

  @extra_keys ~w(
    version_a_name version_a_goal_a version_a_direction_a version_a_goal_b version_a_direction_b
    version_b_name version_b_goal_a version_b_direction_a version_b_goal_b version_b_direction_b
  )

  @slot_fields %{
    "a" => %{
      select: :version_a,
      name: :version_a_name,
      goal_a: :version_a_goal_a,
      dir_a: :version_a_direction_a,
      goal_b: :version_a_goal_b,
      dir_b: :version_a_direction_b
    },
    "b" => %{
      select: :version_b,
      name: :version_b_name,
      goal_a: :version_b_goal_a,
      dir_a: :version_b_direction_a,
      goal_b: :version_b_goal_b,
      dir_b: :version_b_direction_b
    }
  }

  @spec mount_assigns(map()) :: map()
  def mount_assigns(params) do
    adventures = Conversations.adventures()
    adventure_id = adventures |> List.first(%{id: nil}) |> Map.get(:id)

    %{page_title: "Conversations", adventures: adventures}
    |> Map.merge(single_form_state(adventure_id, nil, %{}))
    |> Map.merge(initial_state(adventure_id, params))
    |> Map.merge(Map.new(load_data()))
  end

  @spec single_form_state(String.t() | nil, String.t() | nil, map()) :: map()
  def single_form_state(adventure_id, prev_adventure_id, params) do
    characters = if adventure_id, do: Conversations.characters(adventure_id), else: []
    same? = params["adventure_id"] == prev_adventure_id

    form =
      Map.new(~w(character_a character_b goal_a goal_b), &{&1, if(same?, do: params[&1])})
      |> Map.put("adventure_id", adventure_id)

    %{
      adventure_id: adventure_id,
      characters: characters,
      form: to_form(form, as: :conversation)
    }
  end

  @spec load_data() :: keyword()
  def load_data do
    [
      conversations: Conversations.list(),
      rounds: Conversations.list_rounds(),
      agreement_counts: Conversations.agreement_counts(),
      ranking: Conversations.ranking()
    ]
  end

  @spec initial_state(String.t() | nil, map()) :: map()
  def initial_state(default_adventure_id, %{"next_round" => round_id}) do
    case Conversations.get_round(round_id) do
      %{winner_setup_version_id: winner_id} = round when is_binary(winner_id) ->
        params = %{
          "adventure_id" => round.adventure_id,
          "character_a" => round.character_a_id,
          "character_b" => round.character_b_id,
          "version_a" => winner_id,
          "version_b" => ""
        }

        build_state(round.adventure_id, round.adventure_id, params)

      _ ->
        build_state(default_adventure_id, nil, %{})
    end
  end

  def initial_state(adventure_id, _params), do: build_state(adventure_id, nil, %{})

  @spec build_state(String.t() | nil, String.t() | nil, map()) :: map()
  def build_state(adventure_id, prev_adventure_id, params) do
    characters = if adventure_id, do: Conversations.characters(adventure_id), else: []
    same_adventure? = params["adventure_id"] == prev_adventure_id
    char_a = if(same_adventure?, do: params["character_a"], else: nil)
    char_b = if(same_adventure?, do: params["character_b"], else: nil)
    options = version_options(adventure_id, char_a, char_b)
    valid = Enum.map(options, &elem(&1, 1))

    base = %{
      "adventure_id" => adventure_id,
      "character_a" => char_a,
      "character_b" => char_b,
      "version_a" => keep_valid(params["version_a"], valid),
      "version_b" => keep_valid(params["version_b"], valid)
    }

    form_map = Enum.reduce(@extra_keys, base, &Map.put(&2, &1, params[&1] || ""))

    %{
      round_adventure_id: adventure_id,
      round_characters: characters,
      version_options: options,
      round_form: to_form(form_map, as: :round)
    }
  end

  defp keep_valid(value, valid), do: if(value in valid, do: value, else: "")

  defp version_options(adventure_id, char_a, char_b)
       when is_binary(adventure_id) and is_binary(char_a) and char_a != "" and
              is_binary(char_b) and char_b != "" and char_a != char_b do
    saved = Conversations.setup_versions(adventure_id, char_a, char_b)
    authored = if Enum.any?(saved, & &1.authored), do: [], else: [{"Authored", "authored"}]
    authored ++ Enum.map(saved, &{&1.name, &1.id}) ++ [{"New version", "new"}]
  end

  defp version_options(_adventure_id, _char_a, _char_b) do
    [{"Authored", "authored"}, {"New version", "new"}]
  end

  defp goal_placeholder(characters, id) do
    case Enum.find(characters, &(&1.id == id)) do
      nil -> "The character's first concern"
      character -> Conversations.default_goal(character)
    end
  end

  defp character_label(characters, id, fallback) do
    case Enum.find(characters, &(&1.id == id)) do
      nil -> fallback
      character -> character.name
    end
  end

  defp character_names(conversation) do
    "#{conversation.setups["a"]["name"]} and #{conversation.setups["b"]["name"]}"
  end

  defp round_outcome(%{status: "ready"}), do: "Compare"
  defp round_outcome(%{status: "running"}), do: "Running"
  defp round_outcome(%{status: "failed", failure_reason: reason}), do: "Failed: #{reason}"
  defp round_outcome(%{choice: "both_bad"}), do: "Both bad"
  defp round_outcome(%{winner_setup_version: %{name: name}}), do: "Winner: #{name}"
  defp round_outcome(_round), do: "Compared"

  attr :adventures, :list, required: true
  attr :round_form, :any, required: true
  attr :round_characters, :list, required: true
  attr :version_options, :list, required: true
  attr :agreement_counts, :map, required: true
  attr :ranking, :list, required: true
  attr :rounds, :list, required: true

  @spec panel(map()) :: Phoenix.LiveView.Rendered.t()
  def panel(assigns) do
    ~H"""
    <section class="mt-6">
      <h3 class="font-serif text-lg font-bold">Start a comparison round</h3>
      <.form
        for={@round_form}
        id="round-form"
        phx-change="change_round"
        phx-submit="start_round"
        class="mt-2 grid gap-4 rounded-lg border border-[var(--paper-rule)] p-4 sm:grid-cols-2"
      >
        <div class="sm:col-span-2">
          <.input
            field={@round_form[:adventure_id]}
            type="select"
            label="Adventure"
            options={Enum.map(@adventures, &{&1.title, &1.id})}
          />
        </div>
        <div>
          <.input
            field={@round_form[:character_a]}
            type="select"
            label="First character"
            prompt="Pick a character"
            options={Enum.map(@round_characters, &{&1.name, &1.id})}
          />
        </div>
        <div>
          <.input
            field={@round_form[:character_b]}
            type="select"
            label="Second character"
            prompt="Pick a character"
            options={Enum.map(@round_characters, &{&1.name, &1.id})}
          />
        </div>

        <.version_slot
          form={@round_form}
          slot="a"
          title="First setup version"
          options={@version_options}
          characters={@round_characters}
        />
        <.version_slot
          form={@round_form}
          slot="b"
          title="Second setup version"
          options={@version_options}
          characters={@round_characters}
        />

        <div class="sm:col-span-2">
          <button
            type="submit"
            id="start-round"
            class="rounded bg-[var(--paper-ink)] px-3 py-1.5 text-sm text-[var(--paper-bg)]"
          >
            Start round
          </button>
        </div>
      </.form>
    </section>

    <section id="agreement-counts" class="mt-6 rounded-lg border border-[var(--paper-rule)] p-4">
      <h3 class="font-serif text-lg font-bold">Automatic score agreement</h3>
      <dl class="mt-2 grid grid-cols-3 gap-4 text-sm">
        <div>
          <dt class="text-[var(--paper-muted)]">Agreed</dt>
          <dd id="agreement-agreed" class="text-lg font-bold">{@agreement_counts.agreed}</dd>
        </div>
        <div>
          <dt class="text-[var(--paper-muted)]">Disagreed</dt>
          <dd id="agreement-disagreed" class="text-lg font-bold">{@agreement_counts.disagreed}</dd>
        </div>
        <div>
          <dt class="text-[var(--paper-muted)]">Tied</dt>
          <dd id="agreement-tied" class="text-lg font-bold">{@agreement_counts.tie}</dd>
        </div>
      </dl>
    </section>

    <section :if={@ranking != []} id="ranking" class="mt-6 space-y-4">
      <h3 class="font-serif text-lg font-bold">Setup version ranking</h3>
      <div
        :for={group <- @ranking}
        class="overflow-x-auto rounded-lg border border-[var(--paper-rule)]"
      >
        <p class="border-b border-[var(--paper-rule)] bg-[var(--paper-panel)] px-4 py-2 text-sm font-bold">
          {group.pair_label} ({group.adventure_id})
        </p>
        <table class="min-w-full divide-y divide-[var(--paper-rule)] text-sm">
          <thead class="text-left text-[var(--paper-muted)]">
            <tr>
              <th class="px-4 py-2">Setup version</th>
              <th class="px-4 py-2">Wins</th>
              <th class="px-4 py-2">Comparisons</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-[var(--paper-rule)]">
            <tr :for={row <- group.rows} id={"ranking-version-#{row.version.id}"}>
              <td class="px-4 py-2">{row.version.name}</td>
              <td class="px-4 py-2">{row.wins}</td>
              <td class="px-4 py-2">{row.comparisons}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>

    <section :if={@rounds != []} class="mt-6">
      <h3 class="font-serif text-lg font-bold">Rounds</h3>
      <div class="mt-2 overflow-x-auto rounded-lg border border-[var(--paper-rule)]">
        <table id="rounds" class="min-w-full divide-y divide-[var(--paper-rule)] text-sm">
          <thead class="bg-[var(--paper-panel)] text-left text-[var(--paper-muted)]">
            <tr>
              <th class="px-4 py-2">Started</th>
              <th class="px-4 py-2">Adventure</th>
              <th class="px-4 py-2">Characters</th>
              <th class="px-4 py-2">Status</th>
              <th class="px-4 py-2">Outcome</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-[var(--paper-rule)]">
            <tr :for={r <- @rounds} id={"round-#{r.id}"}>
              <td class="px-4 py-2">
                <.link navigate={~p"/admin/play/conversations/rounds/#{r.id}"} class="underline">
                  {Calendar.strftime(r.inserted_at, "%Y-%m-%d %H:%M")}
                </.link>
              </td>
              <td class="px-4 py-2">{r.adventure_id}</td>
              <td class="px-4 py-2">{character_names(r.left_conversation)}</td>
              <td class="px-4 py-2">{r.status}</td>
              <td class="px-4 py-2">
                <.link navigate={~p"/admin/play/conversations/rounds/#{r.id}"} class="underline">
                  {round_outcome(r)}
                </.link>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
    """
  end

  @spec single_section(map()) :: Phoenix.LiveView.Rendered.t()
  attr :adventures, :list, required: true
  attr :characters, :list, required: true
  attr :form, :any, required: true
  attr :conversations, :list, required: true

  def single_section(assigns) do
    ~H"""
    <section class="mt-8">
      <h3 class="font-serif text-lg font-bold">Single conversation</h3>
      <.form
        for={@form}
        id="conversation-form"
        phx-change="change"
        phx-submit="start"
        class="mt-2 grid gap-4 rounded-lg border border-[var(--paper-rule)] p-4 sm:grid-cols-2"
      >
        <div class="sm:col-span-2">
          <.input
            field={@form[:adventure_id]}
            type="select"
            label="Adventure"
            options={Enum.map(@adventures, &{&1.title, &1.id})}
          />
        </div>
        <div>
          <.input
            field={@form[:character_a]}
            type="select"
            label="First character"
            prompt="Pick a character"
            options={Enum.map(@characters, &{&1.name, &1.id})}
          />
          <.input
            field={@form[:goal_a]}
            type="textarea"
            label="Goal of the first character"
            placeholder={goal_placeholder(@characters, @form[:character_a].value)}
          />
        </div>
        <div>
          <.input
            field={@form[:character_b]}
            type="select"
            label="Second character"
            prompt="Pick a character"
            options={Enum.map(@characters, &{&1.name, &1.id})}
          />
          <.input
            field={@form[:goal_b]}
            type="textarea"
            label="Goal of the second character"
            placeholder={goal_placeholder(@characters, @form[:character_b].value)}
          />
        </div>
        <div class="sm:col-span-2">
          <button
            type="submit"
            id="start-conversation"
            class="rounded bg-[var(--paper-ink)] px-3 py-1 text-sm text-[var(--paper-bg)]"
          >
            Start conversation
          </button>
        </div>
      </.form>
    </section>

    <div class="mt-6 overflow-x-auto rounded-lg border border-[var(--paper-rule)]">
      <table id="conversations" class="min-w-full divide-y divide-[var(--paper-rule)] text-sm">
        <thead class="bg-[var(--paper-panel)] text-left text-[var(--paper-muted)]">
          <tr>
            <th class="px-4 py-2">Started</th>
            <th class="px-4 py-2">Adventure</th>
            <th class="px-4 py-2">Characters</th>
            <th class="px-4 py-2">Status</th>
            <th class="px-4 py-2">Stop reason</th>
            <th class="px-4 py-2">Lines</th>
            <th class="px-4 py-2">Cost (USD)</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-[var(--paper-rule)]">
          <tr :for={c <- @conversations} id={"conversation-#{c.id}"}>
            <td class="px-4 py-2">
              <.link navigate={~p"/admin/play/conversations/#{c.id}"} class="underline">
                {Calendar.strftime(c.inserted_at, "%Y-%m-%d %H:%M")}
              </.link>
            </td>
            <td class="px-4 py-2">{c.adventure_id}</td>
            <td class="px-4 py-2">{character_names(c)}</td>
            <td class="px-4 py-2">{c.status}</td>
            <td class="px-4 py-2">{c.stop_reason}</td>
            <td class="px-4 py-2">{length(c.lines)}</td>
            <td class="px-4 py-2">{usd(c.cost_micro_usd)}</td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  defp usd(micro_usd), do: :erlang.float_to_binary(to_float(micro_usd) / 1_000_000, decimals: 4)
  defp to_float(%Decimal{} = d), do: Decimal.to_float(d)
  defp to_float(n), do: n

  defp version_slot(assigns) do
    keys = Map.fetch!(@slot_fields, assigns.slot)

    assigns =
      assigns
      |> assign(:select_field, assigns.form[keys.select])
      |> assign(:name_field, assigns.form[keys.name])
      |> assign(:goal_a_field, assigns.form[keys.goal_a])
      |> assign(:dir_a_field, assigns.form[keys.dir_a])
      |> assign(:goal_b_field, assigns.form[keys.goal_b])
      |> assign(:dir_b_field, assigns.form[keys.dir_b])
      |> assign(
        :char_a_name,
        character_label(assigns.characters, assigns.form[:character_a].value, "first character")
      )
      |> assign(
        :char_b_name,
        character_label(assigns.characters, assigns.form[:character_b].value, "second character")
      )

    ~H"""
    <div id={"version-slot-#{@slot}"} class="space-y-2 rounded border border-[var(--paper-rule)] p-3">
      <.input
        field={@select_field}
        type="select"
        label={@title}
        prompt="Pick a version"
        options={@options}
      />
      <div :if={@select_field.value == "new"} class="space-y-2 pt-2">
        <.input field={@name_field} type="text" label="Version name" />
        <.input
          field={@goal_a_field}
          type="textarea"
          label={"Goal for #{@char_a_name}"}
          placeholder={goal_placeholder(@characters, @form[:character_a].value)}
        />
        <.input
          field={@dir_a_field}
          type="textarea"
          label={"Direction for #{@char_a_name} (optional)"}
        />
        <.input
          field={@goal_b_field}
          type="textarea"
          label={"Goal for #{@char_b_name}"}
          placeholder={goal_placeholder(@characters, @form[:character_b].value)}
        />
        <.input
          field={@dir_b_field}
          type="textarea"
          label={"Direction for #{@char_b_name} (optional)"}
        />
      </div>
    </div>
    """
  end
end
