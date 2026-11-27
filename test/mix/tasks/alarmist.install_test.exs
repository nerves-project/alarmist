# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule Mix.Tasks.Alarmist.InstallTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  defp install(igniter, argv \\ ["--example-alarms"]) do
    Igniter.compose_task(igniter, "alarmist.install", argv)
  end

  defp content(igniter, path) do
    igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)
  end

  test "changes nothing by default" do
    igniter = test_project() |> install([]) |> assert_unchanged()

    assert igniter.notices == []
  end

  describe "--example-alarms" do
    test "creates and registers two managed alarms" do
      igniter =
        test_project()
        |> install()
        |> assert_creates("lib/test/alarms/network_down.ex")
        |> assert_creates("lib/test/alarms/network_unstable.ex")
        |> assert_has_notice(&(&1 =~ "Test.Alarms.NetworkDown is an example"))

      assert content(igniter, "config/config.exs") =~
               "config :alarmist, managed_alarms: [Test.Alarms.NetworkDown, Test.Alarms.NetworkUnstable]"
    end

    test "is idempotent" do
      igniter = test_project() |> install() |> apply_igniter!() |> install() |> assert_unchanged()

      assert igniter.notices == []
    end

    test "keeps the alarms that are already registered" do
      config = """
      import Config

      config :alarmist, managed_alarms: [Test.Existing]
      """

      test_project(files: %{"config/config.exs" => config})
      |> install()
      |> assert_has_patch("config/config.exs", """
      + |  managed_alarms: [Test.Existing, Test.Alarms.NetworkDown, Test.Alarms.NetworkUnstable]
      """)
    end

    test "warns when managed_alarms is not a literal list" do
      config = """
      import Config

      alarms = [Test.Existing]
      config :alarmist, managed_alarms: alarms
      """

      test_project(files: %{"config/config.exs" => config})
      |> install()
      |> assert_unchanged("config/config.exs")
      |> assert_has_warning(&(&1 =~ "not a literal list"))
    end

    test "adds nothing when another config file sets managed_alarms" do
      target = """
      import Config

      config :alarmist, managed_alarms: [Test.Existing]
      """

      test_project(files: %{"config/target.exs" => target})
      |> install()
      |> assert_unchanged()
      |> assert_has_warning(&(&1 =~ "config/target.exs sets `managed_alarms`"))
    end

    test "the alarms compile and do what they say" do
      igniter = test_project(app_name: :alarmist_install_test) |> install()

      for file <- ["network_down", "network_unstable"] do
        Code.compile_string(content(igniter, "lib/alarmist_install_test/alarms/#{file}.ex"))
      end

      input = AlarmistInstallTest.Alarms.InternetUnreachable
      down = AlarmistInstallTest.Alarms.NetworkDown
      unstable = AlarmistInstallTest.Alarms.NetworkUnstable

      on_exit(fn ->
        Alarmist.remove_managed_alarm(down)
        Alarmist.remove_managed_alarm(unstable)
        :alarm_handler.clear_alarm(input)
      end)

      assert :ok = Alarmist.add_managed_alarm(down)
      assert :ok = Alarmist.add_managed_alarm(unstable)
      Alarmist.subscribe(unstable)

      for _ <- 1..5 do
        :alarm_handler.set_alarm({input, nil})
        :alarm_handler.clear_alarm(input)
      end

      assert_receive %Alarmist.Event{id: ^unstable, state: :set}, 1_000
      refute down in Alarmist.get_alarm_ids()
    end
  end
end
