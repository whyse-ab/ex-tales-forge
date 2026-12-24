defmodule TalesForgeWeb.FrontDoor do
  @moduledoc """
  The public front door at `/` for a signed-out visitor (Slick's front-door
  mock, manuscript skin, always the dark room): the pitch, how it works, the
  world of Merovingia, the portrait strip and the "Built with Grok" line.
  Static text and images only: no database, no AI call. Styles are in
  `assets/css/front_door.css`.
  """
  use TalesForgeWeb, :html

  @begin_path "/sign-in?" <> URI.encode_query(%{"return_to" => "/new/tin_valley"})

  @portraits [
    {"human-ranger-female", "Human ranger in leather with two knives"},
    {"human-noble-male", "Human nobleman in a green velvet coat"},
    {"human-warrior-female", "Human warrior in plate armour"},
    {"human-ranger-male", "Human ranger in a worn cloak"},
    {"dwarf-ranger-male", "Dwarf ranger with a bow"},
    {"human-warrior-male", "Human warrior in plate armour with a sword"}
  ]

  @baronies [
    {"Vallombre",
     "Baroness Nyra Beaumont rules by mist and spies, and is in open feud with Lumière."},
    {"Ferroigne",
     "Baron Thrain Leclerc forges the realm’s iron and hosts the Miners Guild. He feuds with Sylvaine over the ground he digs."},
    {"Montfort",
     "Baron Garrick Beaumont feeds the realm from the central plains, and smuggles with Vallombre. A poisoned well sits between him and Rochedur."},
    {"Aquilon",
     "Baroness Elara Thorne holds the northern fleet. Her alliance with Montfort is broken, over heirlooms taken from the ruins."}
  ]

  attr :flash, :map, required: true
  attr :begin, :string, default: @begin_path
  attr :portraits, :list, default: @portraits
  attr :baronies, :list, default: @baronies

  @doc "The whole front door."
  def page(assigns) do
    ~H"""
    <div class="ui-manuscript ms-front">
      <div class="ms-front-wrap">
        <header class="ms-front-top">
          <a href={~p"/sign-in"} id="front-sign-in" class="ms-front-link">Sign in</a>
        </header>
        <main class="ms-front-hero">
          <div>
            <h1>Tales Forge</h1>
            <p class="ms-front-pitch">Walk your own road in a realm that remembers.</p>
            <p class="ms-front-sub">
              Tales Forge is an open story run by a Game Master who answers whatever you choose to say or do. Every place you visit has its own history, and the people you meet are already chasing their own ambitions when you walk through the door. Help someone today and they may stand by you later; cross them and your name travels ahead of you.
            </p>
            <div class="ms-front-cta">
              <a href={@begin} id="begin-top" class="ms-front-btn">Begin a tale</a>
              <a href="#how" class="ms-front-link">How it works</a>
            </div>
          </div>
          <figure class="ms-front-plate">
            <img
              src="/images/front-door/human-noble-female-480.webp"
              srcset="/images/front-door/human-noble-female-480.webp 480w, /images/front-door/human-noble-female-960.webp 960w"
              sizes="(min-width: 60rem) 22rem, 90vw"
              width="480"
              height="640"
              alt="Portrait of Nyra Beaumont, Baroness of Vallombre, in a dark velvet gown, watchful"
            />
            <figcaption>Nyra Beaumont · Baroness of Vallombre</figcaption>
          </figure>
        </main>
      </div>

      <section id="how" class="ms-front-how">
        <div class="ms-front-wrap">
          <h2>How it works</h2>
          <ol class="ms-front-steps">
            <li>
              <b>Go where you please</b>
              <span>
                Talk your way past a gate, slip out before dawn, or take a road nobody recommended. Your own words decide what happens next.
              </span>
            </li>
            <li>
              <b>Everyone keeps their own plans</b>
              <span>
                Merchants guard their debts, lords watch their rivals, and old soldiers hold loyalties that started long before your tale began. They act whether you step in or leave them to it.
              </span>
            </li>
            <li>
              <b>Your name travels ahead of you</b>
              <span>
                People remember who paid them, who lied to them, and who stood beside them when things turned ugly. Whatever you set in motion follows you down the road.
              </span>
            </li>
          </ol>
          <div class="ms-front-example">
            <span class="ms-front-tag">Example</span>
            <p class="ms-front-you">
              “I'm a retired caravan guard. I don't trust guilds, and I'm good with a bow.”
            </p>
            <p>
              The GM writes: a human ranger, forty, sharp-eyed, a scar from the Tin Road, and a grudge to go with it.
            </p>
          </div>
        </div>
      </section>

      <section id="world" class="ms-front-world">
        <div class="ms-front-wrap">
          <p class="ms-front-kicker">The world you play in</p>
          <h2>Merovingia</h2>
          <div class="ms-front-lede">
            <p>
              Merovingia is a kingdom of twelve baronies, under a young king who cannot hold them. The barons and baronesses scheme, blockade one another, and break oaths over ruins and roads, each watching the others more closely than they watch the crown.
            </p>
            <p>
              That friction pulls you into intrigue — plots and human trouble, in a land where magic is rare but real.
            </p>
          </div>
          <h3 class="ms-front-baron-head">The baronies</h3>
          <p class="ms-front-of-twelve">Four of the twelve.</p>
          <ul class="ms-front-barons">
            <li :for={{name, text} <- @baronies}><b>{name}</b><span>{text}</span></li>
          </ul>
          <div class="ms-front-begin">
            <p>Your tale begins in Tin Valley, a mining valley on the border of Vallombre.</p>
            <a href={@begin} class="ms-front-btn">Begin a tale</a>
          </div>
        </div>
      </section>

      <div class="ms-front-wrap">
        <section class="ms-front-faces">
          <h2>Some faces from Merovingia</h2>
          <div class="ms-front-strip">
            <img
              :for={{file, alt} <- @portraits}
              src={"/images/front-door/#{file}-480.webp"}
              width="480"
              height="640"
              loading="lazy"
              alt={alt}
            />
          </div>
        </section>
        <div class="ms-front-final">
          <a href={@begin} class="ms-front-btn">Begin a tale</a>
        </div>
        <footer class="ms-front-foot">
          <span class="ms-front-grok">
            <b>Built with Grok</b> · the game master runs on xAI Grok, the portraits on Grok Imagine.
          </span>
          <span>© 2026 Tales Forge</span>
        </footer>
      </div>
    </div>
    <Layouts.flash_group flash={@flash} />
    """
  end
end
