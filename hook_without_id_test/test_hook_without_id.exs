
Application.put_env(:sample, Example.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 5003],
  server: true,
  live_view: [signing_salt: "bbbbbbbb"],
  secret_key_base: String.duplicate("b", 64)
)

Mix.install([
  {:plug_cowboy, "~> 2.5"},
  {:jason, "~> 1.0"},
  {:phoenix, "~> 1.7"},
  # Using LOCAL version of phoenix_live_view to test our changes!
  {:phoenix_live_view, path: "/home/naina/Documents/projects/phoenix_live_view", override: true}
])

# Build the JS assets from the local repository to use our changes
path = "/home/naina/Documents/projects/phoenix_live_view"
System.cmd("npm", ["install"], cd: path, into: IO.binstream())
System.cmd("mix", ["assets.build"], cd: path, into: IO.binstream())

defmodule Example.ErrorView do
  def render(template, _), do: Phoenix.Controller.status_message_from_template(template)
end

defmodule Example.HookLive do
  use Phoenix.LiveView, layout: {__MODULE__, :live}

  def mount(_params, _session, socket) do
    {:ok, assign(socket, count: 0, message: "Initial message")}
  end

  def handle_event("increment", _, socket) do
    # This updates nested data which triggers hook updates
    {:noreply, update(socket, :count, &(&1 + 1))}
  end

  def handle_event("update-message", _, socket) do
    # This also triggers nested data update
    {:noreply, assign(socket, message: "Updated message - #{socket.assigns.count}")}
  end

  def render("live.html", assigns) do
    ~H"""
    <script src="/assets/phoenix/phoenix.js"></script>
    <script src="/assets/phoenix_live_view/phoenix_live_view.js"></script>
    <script>
      // Custom hook without ID attribute - this should trigger the error
      window.MyHook = {
        mounted() {
          console.log("MyHook mounted (without ID)");
          this.el.addEventListener('click', () => {
            this.pushEvent('increment');
          });
        },
        updated() {
          console.log("MyHook updated (this should fail without ID)");
        }
      }
      
      let liveSocket = new window.LiveView.LiveSocket("/live", window.Phoenix.Socket, {
        hooks: {
          MyHook: window.MyHook
        }
      })
      liveSocket.connect()
      window.liveSocket = liveSocket
    </script>
    <style>
      body { font-family: sans-serif; padding: 2rem; }
      .hook-container { 
        border: 2px solid red; 
        padding: 1rem; 
        margin: 1rem 0;
        cursor: pointer;
      }
      .button { 
        padding: 0.5rem 1rem; 
        margin: 0.5rem; 
        background: blue; 
        color: white;
        border: none;
        cursor: pointer;
      }
      .info { 
        background: #f0f0f0; 
        padding: 1rem; 
        margin: 1rem 0;
      }
    </style>
    <h1 class="text-2xl font-bold mb-4">Hook Without ID Test</h1>
    <div class="info">
      <p><strong>Issue:</strong> Custom hook without ID attribute throws compile-time error</p>
      <p><strong>Expected:</strong> Warning message instead of error</p>
      <p><strong>Result:</strong> IO.warn during compilation, hook still works but with warning</p>
    </div>
    <div class="info">
      <p><strong>Current Count:</strong> <%= @count %></p>
      <p><strong>Current Message:</strong> <%= @message %></p>
    </div>
    <div class="hook-container" phx-hook="MyHook">
      Click me to increment count (hook without ID attribute - should see warning)
    </div>
    <div>
      <button class="button" phx-click="increment">Increment via Event</button>
      <button class="button" phx-click="update-message">Update Message</button>
    </div>
    <p>Check the browser console for errors.</p>
    <%= @inner_content %>
    """
  end

  def render(assigns) do
    ~H"""
    <!-- This is the default render -->
    """
  end
end

defmodule Example.Router do
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug(:accepts, ["html"])
  end

  scope "/", Example do
    pipe_through(:browser)
    live("/", HookLive, :index)
  end
end

defmodule Example.Endpoint do
  use Phoenix.Endpoint, otp_app: :sample
  socket("/live", Phoenix.LiveView.Socket)

  plug(Plug.Static, from: {:phoenix, "priv/static"}, at: "/assets/phoenix")
  plug(Plug.Static, from: {:phoenix_live_view, "priv/static"}, at: "/assets/phoenix_live_view")

  plug(Example.Router)
end

{:ok, _} = Supervisor.start_link([Example.Endpoint], strategy: :one_for_one)
Process.sleep(:infinity)
