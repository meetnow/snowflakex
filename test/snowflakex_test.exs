# Created by Patrick Schneider on 03.11.2026.
# Copyright (c) 2026 MeetNow! GmbH

defmodule SnowflakexTest do
  use ExUnit.Case, async: true
  doctest Snowflakex

  describe "new/0" do
    test "returns positive integers that fit into 63 bits" do
      assert {:ok, id} = Snowflakex.new()
      assert is_integer(id)
      assert id > 0 and id < Bitwise.bsl(1, 63)
    end

    test "returns strictly increasing IDs" do
      ids = for _ <- 1..10_000, do: Snowflakex.new!()
      assert ids == Enum.sort(ids)
      assert ids == Enum.dedup(ids)
    end

    test "returns unique IDs to concurrent callers" do
      ids =
        1..50
        |> Task.async_stream(fn _ -> for _ <- 1..1_000, do: Snowflakex.new!() end)
        |> Enum.flat_map(fn {:ok, ids} -> ids end)

      assert length(ids) == 50_000
      assert length(Enum.uniq(ids)) == 50_000
    end

    test "embeds the configured machine id and the current time" do
      before = System.system_time(:millisecond)
      id = Snowflakex.new!()
      later = System.system_time(:millisecond)

      assert %{machine_id: 42, timestamp: timestamp} = Snowflakex.decompose(id)
      assert timestamp in before..later
    end
  end

  describe "decompose/1" do
    test "reverses compose/3" do
      for {ts, machine_id, seq} <- [{0, 0, 0}, {123_456_789, 1023, 4095}, {1, 512, 1}] do
        id = Snowflakex.compose(ts, machine_id, seq)

        assert Snowflakex.decompose(id) == %{
                 timestamp: ts + Snowflakex.epoch(),
                 machine_id: machine_id,
                 sequence: seq
               }
      end
    end

    test "rejects non-snowflakes" do
      assert_raise FunctionClauseError, fn -> Snowflakex.decompose(-1) end
      assert_raise MatchError, fn -> Snowflakex.decompose(Bitwise.bsl(1, 63)) end
    end
  end

  describe "compose/3" do
    test "accepts the bounds of every component" do
      assert Snowflakex.compose(0, 0, 0) == 0
      max_rel = Snowflakex.max_timestamp() - Snowflakex.epoch()

      assert Snowflakex.compose(max_rel, Snowflakex.max_machine_id(), Snowflakex.max_sequence()) ==
               Bitwise.bsl(1, 63) - 1
    end

    test "rejects out of range components instead of truncating them" do
      max_rel = Snowflakex.max_timestamp() - Snowflakex.epoch()

      assert_raise FunctionClauseError, fn -> Snowflakex.compose(-1, 0, 0) end
      assert_raise FunctionClauseError, fn -> Snowflakex.compose(max_rel + 1, 0, 0) end
      assert_raise FunctionClauseError, fn -> Snowflakex.compose(0, -1, 0) end
      assert_raise FunctionClauseError, fn -> Snowflakex.compose(0, 1024, 0) end
      assert_raise FunctionClauseError, fn -> Snowflakex.compose(0, 0, -1) end
      assert_raise FunctionClauseError, fn -> Snowflakex.compose(0, 0, 4096) end
    end
  end

  describe "timestamp/1 and to_datetime/1" do
    test "return the creation time of a new ID" do
      before = System.system_time(:millisecond)
      id = Snowflakex.new!()
      later = System.system_time(:millisecond)

      assert Snowflakex.timestamp(id) in before..later

      assert Snowflakex.to_datetime(id) ==
               DateTime.from_unix!(Snowflakex.timestamp(id), :millisecond)
    end

    test "handle the first and the last possible ID" do
      assert Snowflakex.timestamp(0) == Snowflakex.epoch()
      assert Snowflakex.to_datetime(0) == ~U[2016-12-05 08:51:41.749Z]

      last = Bitwise.bsl(1, 63) - 1
      assert Snowflakex.timestamp(last) == Snowflakex.max_timestamp()
      assert Snowflakex.to_datetime(last).year == 2086
    end

    test "reject non-snowflakes" do
      assert_raise FunctionClauseError, fn -> Snowflakex.timestamp(-1) end
      assert_raise MatchError, fn -> Snowflakex.to_datetime(Bitwise.bsl(1, 63)) end
    end
  end

  describe "lower_bound/1 and upper_bound/1" do
    test "span all IDs of a millisecond" do
      ms = 1_700_000_000_000

      assert Snowflakex.decompose(Snowflakex.lower_bound(ms)) ==
               %{timestamp: ms, machine_id: 0, sequence: 0}

      assert Snowflakex.decompose(Snowflakex.upper_bound(ms)) ==
               %{timestamp: ms, machine_id: 1023, sequence: 4095}

      assert Snowflakex.upper_bound(ms) + 1 == Snowflakex.lower_bound(ms + 1)
    end

    test "round trip time -> first ID -> time" do
      for ms <- [Snowflakex.epoch(), 1_700_000_000_000, Snowflakex.max_timestamp()] do
        assert ms |> Snowflakex.lower_bound() |> Snowflakex.timestamp() == ms
        assert ms |> Snowflakex.upper_bound() |> Snowflakex.timestamp() == ms
      end

      datetime = ~U[2024-02-29 12:34:56.789Z]

      assert datetime |> Snowflakex.lower_bound() |> Snowflakex.to_datetime() == datetime
      assert datetime |> Snowflakex.upper_bound() |> Snowflakex.to_datetime() == datetime
    end

    test "map the epoch and the maximum timestamp to the extreme IDs" do
      assert Snowflakex.lower_bound(Snowflakex.epoch()) == 0
      assert Snowflakex.upper_bound(Snowflakex.max_timestamp()) == Bitwise.bsl(1, 63) - 1
      assert Snowflakex.lower_bound(Snowflakex.max_timestamp()) > 0
    end

    test "truncate DateTimes to the millisecond" do
      with_micro = ~U[2024-02-29 12:34:56.789999Z]
      ms = DateTime.to_unix(with_micro, :millisecond)

      assert Snowflakex.lower_bound(with_micro) == Snowflakex.lower_bound(ms)
      assert Snowflakex.upper_bound(with_micro) == Snowflakex.upper_bound(ms)
    end

    test "accept DateTimes in other time zones" do
      shifted = %DateTime{
        year: 2024,
        month: 2,
        day: 29,
        hour: 13,
        minute: 34,
        second: 56,
        microsecond: {789_000, 3},
        time_zone: "Fixed/Plus1",
        zone_abbr: "+01",
        utc_offset: 3600,
        std_offset: 0
      }

      assert Snowflakex.lower_bound(shifted) ==
               Snowflakex.lower_bound(~U[2024-02-29 12:34:56.789Z])
    end

    test "bracket IDs generated within a time range" do
      before = System.system_time(:millisecond)
      id = Snowflakex.new!()
      later = System.system_time(:millisecond)

      assert id in Snowflakex.lower_bound(before)..Snowflakex.upper_bound(later)
    end

    test "reject times before the Snowflakex epoch or beyond 41 bits" do
      for fun <- [&Snowflakex.lower_bound/1, &Snowflakex.upper_bound/1] do
        assert_raise FunctionClauseError, fn -> fun.(Snowflakex.epoch() - 1) end
        assert_raise FunctionClauseError, fn -> fun.(Snowflakex.max_timestamp() + 1) end
        assert_raise FunctionClauseError, fn -> fun.(~U[2016-12-05 08:51:41.748Z]) end
        assert_raise FunctionClauseError, fn -> fun.(~U[2087-01-01 00:00:00Z]) end
        assert_raise FunctionClauseError, fn -> fun.(1.5) end
        assert_raise FunctionClauseError, fn -> fun.("2024") end
      end
    end
  end
end
