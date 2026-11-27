# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule Mix.Tasks.Alarmist.Install.Docs do
  @moduledoc false

  @spec short_doc() :: String.t()
  def short_doc() do
    "Installs Alarmist in your project."
  end

  @spec example() :: String.t()
  def example() do
    "mix igniter.install alarmist"
  end

  @spec long_doc() :: String.t()
  def long_doc() do
    """
    #{short_doc()}

    Alarmist works as soon as it is a dependency: it starts with your
    application and takes over from the default `:alarm_handler` handler, so
    there is nothing to configure.

    ## Example

    ```bash
    #{example()}
    ```

    ## Options

    * `--example-alarms` - Generate two managed alarms to start from,
      `MyApp.Alarms.NetworkDown` and `MyApp.Alarms.NetworkUnstable`, and list
      them under `config :alarmist, managed_alarms: [...]` in
      `config/config.exs`.
    """
  end
end

if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Alarmist.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()}"

    @moduledoc __MODULE__.Docs.long_doc()

    use Igniter.Mix.Task

    alias Igniter.Project.Config
    alias Igniter.Project.Module, as: ProjectModule

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :alarmist,
        example: __MODULE__.Docs.example(),
        schema: [example_alarms: :boolean]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      if igniter.args.options[:example_alarms] do
        add_example_alarms(igniter)
      else
        igniter
      end
    end

    defp add_example_alarms(igniter) do
      input = ProjectModule.module_name(igniter, "Alarms.InternetUnreachable")
      down = ProjectModule.module_name(igniter, "Alarms.NetworkDown")
      unstable = ProjectModule.module_name(igniter, "Alarms.NetworkUnstable")

      # A list set after config.exs is evaluated would replace this one
      elsewhere =
        Enum.find(["target.exs", "runtime.exs"], fn file ->
          Igniter.exists?(igniter, Path.join("config", file)) and
            Config.configures_key?(igniter, file, :alarmist, [:managed_alarms])
        end)

      if elsewhere do
        Igniter.add_warning(igniter, """
        alarmist: config/#{elsewhere} sets `managed_alarms`, so the example alarms
        were not added.
        """)
      else
        igniter
        |> create_alarm(down, down_contents(input))
        |> create_alarm(unstable, unstable_contents(input))
        |> register_alarms([down, unstable])
      end
    end

    defp create_alarm(igniter, alarm, contents) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, alarm)

      if exists? do
        igniter
      else
        igniter
        |> ProjectModule.create_module(alarm, contents)
        |> Igniter.add_notice("""
        alarmist: #{inspect(alarm)} is an example of a managed alarm. See its
        documentation for how to try it.
        """)
      end
    end

    defp down_contents(input) do
      """
      @moduledoc \"\"\"
      Set when the internet has been unreachable for 5 seconds straight

      Short outages don't set this alarm. Try it at the IEx prompt:

          :alarm_handler.set_alarm({#{inspect(input)}, nil})
          Alarmist.info()

      Wait 5 seconds and run `Alarmist.info()` again. Clear it with:

          :alarm_handler.clear_alarm(#{inspect(input)})

      Have the code that checks the connection set and clear
      `#{inspect(input)}`.
      \"\"\"
      use Alarmist.Alarm

      alarm_if do
        debounce(#{inspect(input)}, 5_000)
      end
      """
    end

    defp unstable_contents(input) do
      """
      @moduledoc \"\"\"
      Set when the internet connection keeps going up and down

      Each outage can be too short to set `NetworkDown`. This alarm is set when
      `#{inspect(input)}` has been set and cleared 5 times in a minute. Try it
      at the IEx prompt:

          for _ <- 1..5 do
            :alarm_handler.set_alarm({#{inspect(input)}, nil})
            :alarm_handler.clear_alarm(#{inspect(input)})
          end

          Alarmist.info()
      \"\"\"
      use Alarmist.Alarm

      alarm_if do
        intensity(#{inspect(input)}, 5, 60_000)
      end
      """
    end

    defp register_alarms(igniter, alarms) do
      Config.configure(igniter, "config.exs", :alarmist, [:managed_alarms], alarms,
        updater: fn zipper ->
          Enum.reduce_while(alarms, {:ok, zipper}, fn alarm, {:ok, zipper} ->
            case Igniter.Code.List.append_new_to_list(zipper, alarm) do
              {:ok, zipper} -> {:cont, {:ok, zipper}}
              :error -> {:halt, {:warning, not_a_list_warning(alarms)}}
            end
          end)
        end
      )
    end

    defp not_a_list_warning(alarms) do
      """
      alarmist: `managed_alarms` in config/config.exs is not a literal list. Add
      #{Enum.map_join(alarms, " and ", &inspect/1)} to it.
      """
    end
  end
else
  defmodule Mix.Tasks.Alarmist.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()} | Install `igniter` to use"

    @moduledoc __MODULE__.Docs.long_doc()

    use Mix.Task

    @impl Mix.Task
    def run(_argv) do
      Mix.shell().error("""
      The task 'alarmist.install' requires igniter. Please install igniter and try again.

      For more information, see: https://igniter.hexdocs.pm/readme.html#installation
      """)

      exit({:shutdown, 1})
    end
  end
end
