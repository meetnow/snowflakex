# Created by Patrick Schneider on 05.12.2016.
# Copyright (c) 2016,2020,2026 MeetNow! GmbH

defmodule Snowflakex do
  @moduledoc """
  Generates unique, roughly time-ordered 64-bit ID numbers ("snowflakes")
  without coordination between nodes.

  Snowflakex is modeled after Twitter's Snowflake. Every ID is a positive
  integer composed of (from most to least significant bit):

    * 1 unused sign bit, always `0`
    * 41 bits timestamp in milliseconds since the Snowflakex epoch
      (`2016-12-05T08:51:41.749Z`), which lasts for about 69 years
    * 10 bits machine id, allowing up to 1024 generating nodes
    * 12 bits sequence number, allowing up to 4096 IDs per millisecond and node

  ## Configuration

  Every node generating IDs needs a machine id between `0` and `1023` that is
  unique among all nodes:

      config :snowflakex, machine_id: 123

  The application refuses to start without a valid machine id.

  ## Usage

      iex> {:ok, id} = Snowflakex.new()
      iex> is_integer(id)
      true

  """

  @timestamp_bits 41
  @machine_id_bits 10
  @sequence_bits 12

  @epoch 1_480_927_901_749
  @max_machine_id Bitwise.bsl(1, @machine_id_bits) - 1
  @max_sequence Bitwise.bsl(1, @sequence_bits) - 1

  @typedoc "A snowflake ID, a non-negative integer of at most 63 bits."
  @type t :: non_neg_integer()

  @typedoc "The components of a snowflake, as returned by `decompose/1`."
  @type components :: %{
          timestamp: integer(),
          machine_id: 0..1023,
          sequence: 0..4095
        }

  @doc """
  Obtains a new snowflake.

  Returns `{:ok, snowflake}` or `{:error, message}`, the latter only when the
  system clock moved backwards since the last ID was generated.

  ## Examples

      iex> {:ok, id} = Snowflakex.new()
      iex> id > 0
      true

  """
  @spec new() :: {:ok, t()} | {:error, String.t()}
  def new do
    case GenServer.call(Snowflakex.Worker, :new) do
      {:ok, snowflake} -> {:ok, snowflake}
      {:error, %Snowflakex.ClockError{message: message}} -> {:error, message}
    end
  end

  @doc """
  Obtains a new snowflake.

  Raises `Snowflakex.ClockError` when the system clock moved backwards since
  the last ID was generated.

  ## Examples

      iex> id = Snowflakex.new!()
      iex> id > 0
      true

  """
  @spec new!() :: t()
  def new! do
    case GenServer.call(Snowflakex.Worker, :new) do
      {:ok, snowflake} -> snowflake
      {:error, %Snowflakex.ClockError{} = error} -> raise error
    end
  end

  @doc """
  Splits a snowflake into its components.

  The `:timestamp` is given in milliseconds since the Unix epoch and can be
  converted with `DateTime.from_unix!(timestamp, :millisecond)`.

  ## Examples

      iex> Snowflakex.decompose(4_194_476_039)
      %{timestamp: 1_480_927_902_749, machine_id: 42, sequence: 7}

      iex> id = Snowflakex.new!()
      iex> %{machine_id: 42} = Snowflakex.decompose(id)

  """
  @spec decompose(t()) :: components()
  def decompose(snowflake) when is_integer(snowflake) and snowflake >= 0 do
    <<0::1, timestamp::@timestamp_bits, machine_id::@machine_id_bits, sequence::@sequence_bits>> =
      <<snowflake::64>>

    %{timestamp: timestamp + @epoch, machine_id: machine_id, sequence: sequence}
  end

  @doc """
  Returns the Snowflakex epoch in milliseconds since the Unix epoch.

  ## Examples

      iex> Snowflakex.epoch() |> DateTime.from_unix!(:millisecond)
      ~U[2016-12-05 08:51:41.749Z]

  """
  @spec epoch() :: pos_integer()
  def epoch, do: @epoch

  @doc """
  Returns the highest machine id that can be configured.
  """
  @spec max_machine_id() :: pos_integer()
  def max_machine_id, do: @max_machine_id

  @doc false
  def max_sequence, do: @max_sequence

  @doc false
  def compose(timestamp, machine_id, sequence) do
    <<snowflake::64>> =
      <<0::1, timestamp::@timestamp_bits, machine_id::@machine_id_bits, sequence::@sequence_bits>>

    snowflake
  end
end
