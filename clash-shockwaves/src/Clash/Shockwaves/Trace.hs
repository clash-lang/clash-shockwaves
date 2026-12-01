{-|





This module is intended to be imported qualified.

-}

{-# LANGUAGE AllowAmbiguousTypes #-}
{-# LANGUAGE ConstraintKinds #-}
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE StandaloneKindSignatures #-}
{-# LANGUAGE TypeFamilies #-}

module Clash.Signal.Trace (

  -- * Simulation and tracing
  Traceable,
  Simulation,
  Trace.Times(..), Trace.times,
  Trace.Config(..),
  simulate, simulateWith,
  emptySim,
  setStartStop, setClockStart, setTimes,
  fetch,

  -- ** Clock signals
  Trace.ClockWave,
  Trace.clockWave,

  -- ** Tracing
  trace,
  traceVec,
  traceReset, traceEnable,
  traceUntyped,

  -- ** Traces
  Trace,
  toTrace, fromTrace,
  addTrace,
  fetchTrace,
  clockTrace,

  -- ** Helper types
  Trace.Period, Trace.Width, Trace.Value,
  TraceMap,

  -- * VCD File generation
  vcdTextJson,
  writeVcdJson,
  writeVcd,

  -- * Storing signals
  -- ** Storing
  store,
  stores,
  storeSignal,
  storeTrace,
  storeTraces,

  -- ** Loading
  load,
  loads,
  loadSignal,
  loadSignals,
  loadTrace,
  loadTraces,

  -- ** Inspecting signal dump files
  Store.FileHeader(..),
  Store.SignalDescr(..),
  DataType.DataType(..),
  Store.loadHeader,

  -- * Deprecated tracing functions
  -- ** Simple
  Old.traceSignal1, Old.traceVecSignal1,
  -- ** Tracing in a multi-clock environment
  Old.traceSignal, Old.traceVecSignal,
  -- * VCD generation
  Old.dumpVCD,
  -- * Replay functions
  Old.dumpReplayable, Old.replay,
) where


import Clash.Signal (KnownDomain, Signal, Bundle, Unbundled, Reset, Enable)
import Clash.Sized.Vector (Vec)
import Clash.Time (Time, AtOrForTime)

import Clash.Class.BitPack (BitPack)
import Clash.XException (NFDataX)
import Data.Typeable (Typeable)

import Data.ByteString.Lazy (ByteString)
import Data.Text (Text)
import GHC.Stack (HasCallStack)
import GHC.TypeLits (KnownNat)

import qualified Clash.Signal.Internal.Trace as Trace
import qualified Clash.Signal.Internal.Trace.Vcd as Vcd
import qualified Clash.Signal.Internal.Trace.Store as Store
import qualified Clash.Signal.Internal.Trace.DataType as DataType
import qualified Clash.Signal.Internal.Trace.OldTrace as Old


type Traceable a = (NFDataX a, BitPack a, Typeable a, Shockwaves a)

type Simulation = Trace.Simulation Shockwaves

-- | Simulate a design by forcefully evaluating an output signal.
-- If a list of signal names is provided, the simulation will stop early
-- if all signals were found.
simulate ::
  forall dom a.
  KnownDomain dom =>
  NFDataX a =>
  -- | Duration after clock start
  Time ->
  -- | Clock waves to render
  [Trace.ClockWave] ->
  -- | Names of the traces you definitely want to be in the output
  [String] ->
  -- | (One of) the outputs of the circuit containing the traces
  Signal dom a ->
  IO (Either String Simulation)
simulate = Trace.simulate @Shockwaves @dom @a

-- | Simulate a design by forcefully evaluating an output signal.
-- Like 'simulate', but with more options.
simulateWith ::
  forall dom a.
  KnownDomain dom =>
  NFDataX a =>
  -- | Trace.Config options.
  Trace.Config ->
  -- | Time window to simulate for.
  Trace.Times ->
  -- | Clock waves to render
  [Trace.ClockWave] ->
  -- | Names of the traces you definitely want to be in the output
  [String] ->
  -- | (One of) the outputs of the circuit containing the traces
  Signal dom a ->
  IO (Either String Simulation)
simulateWith = Trace.simulateWith @Shockwaves

-- | Create an empty simulation from a configuration and time settings.
emptySim :: Trace.Config -> Trace.Times -> IO Simulation
emptySim = Trace.emptySim @Shockwaves

-- | Change when the 'Simulation' starts and stops.
setStartStop :: Time -> AtOrForTime -> Simulation -> Simulation
setStartStop = Trace.setStartStop @Shockwaves

-- | Change when the clocks start in a 'Simulation'.
setClockStart :: Time -> Simulation -> Simulation
setClockStart = Trace.setClockStart @Shockwaves

-- | Change the start, stop and clock start times in a 'Simulation'.
setTimes :: Trace.Times -> Simulation -> Simulation
setTimes = Trace.setTimes @Shockwaves

-- | Retrieve a 'Signal' from the captured traces.
fetch ::
  forall dom a.
  KnownDomain dom =>
  Traceable a =>
  String ->
  Simulation ->
  Either String (Signal dom a)
fetch = Trace.fetch @Shockwaves @dom

-- | Trace a 'Signal'.
-- This converts the signal to a trace, and stores it in global storage.
trace ::
  forall dom a.
  KnownDomain dom =>
  Traceable a =>
  String ->
  Signal dom a ->
  Signal dom a
trace = Trace.trace @Shockwaves

-- | Trace all values in a vector signal individually.
traceVec ::
  forall dom a n.
  KnownDomain dom =>
  Traceable a =>
  KnownNat n =>
  String ->
  Signal dom (Vec n a) ->
  Signal dom (Vec n a)
traceVec = Trace.traceVec @Shockwaves

-- | Like 'trace', but operates on a 'Reset'
traceReset ::
  KnownDomain dom =>
  -- | Name of signal in the simulation output
  String ->
  -- | Reset to trace
  Reset dom ->
  Reset dom
traceReset = Trace.traceReset @Shockwaves

-- Like traceReset for enables
traceEnable ::
  KnownDomain dom =>
  String ->
  Enable dom ->
  Enable dom
traceEnable = Trace.traceEnable @Shockwaves

type Trace = Trace.Trace Shockwaves

-- | Create a 'Trace' from a 'Signal'.
toTrace ::
  KnownDomain dom =>
  Traceable a =>
  Signal dom a ->
  Trace
toTrace = Trace.toTrace @Shockwaves

-- | Create a 'Signal' from a 'Trace'.
-- This checks whether the type is compatible. See also @compatible@.
fromTrace ::
  Traceable a =>
  Trace ->
  Either String (Signal dom a)
fromTrace = Trace.fromTrace @Shockwaves

-- | Add a 'Trace' to a 'Simulation'.
addTrace ::
  String ->
  Trace ->
  Simulation ->
  Either String Simulation
addTrace = Trace.addTrace @Shockwaves

-- | Retrieve a captured 'Trace'.
fetchTrace ::
  String ->
  Simulation ->
  Either String Trace
fetchTrace = Trace.fetchTrace @Shockwaves

-- | Create a clock trace from a domain.
clockTrace ::
  forall dom.
  KnownDomain dom =>
  Trace
clockTrace = Trace.clockTrace @Shockwaves @dom

type TraceMap = Trace.TraceMap Shockwaves

-- | Create a VCD file for the given traces and simulation configuration.
-- Zero-width signals are not included, and instead warnings for these signals
-- are returned.
vcdText ::
  Simulation ->
  Either String (Text, [String])
vcdText = Vcd.vcdText @Shockwaves

-- | Create a VCD file for the given traces and simulation configuration,
-- and write it to a file.
-- Errors if the VCD generation fails.
--
-- __NB__: This function discards the Shockwaves metadata! To use Shockwaves,
-- use 'writeVcdJson'.
writeVcd ::
  HasCallStack =>
  FilePath ->
  Simulation ->
  IO ()
writeVcd = Vcd.writeVcd @Shockwaves

-- | Store a trace in binary form.
store ::
  -- | Name of trace to dump
  String ->
  Simulation ->
  Either String ByteString
store = Store.store @Shockwaves

-- | Store multiple traces into a single binary.
-- All traces must have the same clock period.
stores ::
  -- | Names of traces to dump
  [String] ->
  Simulation ->
  Either String ByteString
stores = Store.stores @Shockwaves

-- | Store a 'Signal' in binary form.
storeSignal ::
  forall dom a.
  KnownDomain dom =>
  Traceable a =>
  -- | Name of trace to dump
  String ->
  -- | Range of samples to dump
  (Int,Int) ->
  -- | The signal to dump
  Signal dom a ->
  ByteString
storeSignal = Store.storeSignal @Shockwaves

-- | Store a single trace as a signal dump.
storeTrace ::
  String ->
  (Int,Int) ->
  Trace ->
  ByteString
storeTrace = Store.storeTrace @Shockwaves

-- | Store multiple traces in a single binary file.
-- All traces must have the same clock period.
storeTraces ::
  (Int,Int) ->
  [(String, Trace)] ->
  Either String ByteString
storeTraces = Store.storeTraces @Shockwaves

-- | Load a trace from binary form.
load ::
  forall dom.
  KnownDomain dom =>
  -- | The name to use for the signal
  String ->
  -- | The binary data
  ByteString ->
  -- | The 'Simulation' to add the signal to
  Simulation ->
  Either String Simulation
load = Store.load @Shockwaves @dom

-- | Load multiple traces from a single binary.
-- The traces will be loaded into a single domain.
loads ::
  forall dom.
  KnownDomain dom =>
  ByteString ->
  Simulation ->
  Either String Simulation
loads = Store.loads @Shockwaves @dom

-- | Load a 'Signal' from binary form.
-- See also @compatible@.
loadSignal ::
  KnownDomain dom =>
  Traceable a =>
  ByteString ->
  Either String (Signal dom a)
loadSignal = Store.loadSignal @Shockwaves

-- | Load multiple 'Signal's from binary form.
-- See also @compatible@.
loadSignals ::
  forall dom a.
  KnownDomain dom =>
  Traceable a =>
  Bundle a =>
  ByteString ->
  Either String (Unbundled dom a)
loadSignals = Store.loadSignals @Shockwaves

-- | Convert binary data into a trace with the given clock period.
loadTrace ::
  Trace.Period ->
  ByteString ->
  Either String Trace
loadTrace = Store.loadTrace @Shockwaves

-- | Load multiple traces from a single binary.
loadTraces ::
  Trace.Period ->
  ByteString ->
  Either String [(String, Trace)]
loadTraces = Store.loadTraces @Shockwaves




-- {- |
-- Copyright  :  (C) 2018, Google Inc.
--                   2019, Myrtle Software Ltd
--                   2022-2026, QBayLogic B.V.
-- License    :  BSD2 (see the file LICENSE)
-- Maintainer :  QBayLogic B.V. <devops@qbaylogic.com>

-- Utilities for tracing signals and dumping them in various ways. Example usage:

-- @
-- import Clash.Prelude hiding (writeFile)
-- import Data.Text.IO  (writeFile)
-- import Clash.Shockwaves
-- import qualified Clash.Shockwaves.Trace as T

-- -- | Count and wrap around
-- subCounter :: SystemClockResetEnable => Signal System (Index 3)
-- subCounter = T.traceSignal1 "sub" counter
--   where
--     counter =
--       register 0 (fmap succ' counter)

--     succ' c
--       | c == maxBound = 0
--       | otherwise     = c + 1

-- -- | Count, but only when my subcounter is wrapping around
-- mainCounter :: SystemClockResetEnable => Signal System (Signed 64)
-- mainCounter = T.traceSignal1 "main" counter
--   where
--     counter =
--       register 0 (fmap succ' $ bundle (subCounter,counter))

--     succ' (sc, c)
--       | sc == maxBound = c + 1
--       | otherwise      = c

-- -- | Collect traces, and dump them to a VCD file.
-- main :: IO ()
-- main = do
--   let cntrOut = exposeClockResetEnable mainCounter systemClockGen systemResetGen enableGen
--   vcd <- T.dumpVCD (0, 100) cntrOut ["main", "sub"]
--   case vcd of
--     Left msg ->
--       error msg
--     Right (contents,meta) -> do
--       writeFile     "mainCounter.vcd"  contents
--       writeFileJSON "mainCounter.json" meta
-- @
-- -}

-- -- adapted from Clash.Signal.Trace

-- {- FOURMOLU_DISABLE -}
-- {-# LANGUAGE CPP #-}
-- {-# LANGUAGE FlexibleContexts #-}
-- {-# LANGUAGE NamedFieldPuns #-}
-- {-# LANGUAGE OverloadedStrings #-}
-- {-# LANGUAGE TypeFamilies #-}
-- {-# LANGUAGE MagicHash #-}

-- {-# OPTIONS_GHC -fplugin GHC.TypeLits.KnownNat.Solver #-}
-- {-# OPTIONS_GHC -fplugin GHC.TypeLits.Normalise       #-}
-- {-# OPTIONS_GHC -Wno-unrecognised-pragmas #-}
-- {-# LANGUAGE AllowAmbiguousTypes #-}

-- module Clash.Shockwaves.Trace
--   (
--   -- * Tracing functions
--   -- ** Simple
--     traceSignal1
--   , traceVecSignal1
--   -- ** Tracing in a multi-clock environment
--   , traceSignal
--   , traceVecSignal

--   -- * VCD dump functions
--   , dumpVCD

--   -- * Replay functions
--   , dumpReplayable
--   , replay

--   -- * Internal
--   -- ** Types
--   , Period
--   , Changed
--   , Value
--   , Width
--   , Maps
--   , TraceMap
--   , TypeRepBS
--   , JSON
--   , AddValue
--   -- ** Functions
--   , traceSignal#
--   , traceVecSignal#
--   , dumpVCD#
--   , dumpVCD##
--   , waitForTraces#
--   , maps#
--   ) where

-- import           Prelude

-- -- Clash:
-- import           Clash.Magic           (clashSimulation)
-- import           Clash.Signal.Internal (fromList)
-- import           Clash.Signal
--   (KnownDomain(..), SDomainConfiguration(..), Signal, bundle, unbundle)
-- import           Clash.Sized.Vector    (Vec, iterateI)
-- import qualified Clash.Sized.Vector    as Vector
-- import           Clash.Class.BitPack   (BitPack, BitSize, pack, unpack)
-- import           Clash.Promoted.Nat    (snatToNum, SNat(..))
-- import           Clash.Signal.Internal (Signal ((:-)), sample)
-- import           Clash.XException      (deepseqX, NFDataX)
-- import           Clash.Sized.Internal.BitVector
--   (BitVector(BV))

-- -- Haskell / GHC:
-- import           Control.Monad         (foldM)
-- import           Data.Bits             (testBit)
-- import           Data.Binary           (encode, decodeOrFail)
-- import           Data.ByteString.Lazy  (ByteString)
-- import qualified Data.ByteString.Lazy  as ByteStringLazy
-- import           Data.Char             (ord, chr)
-- import           Data.IORef
--   (IORef, atomicModifyIORef', atomicWriteIORef, newIORef, readIORef)
-- #if !MIN_VERSION_base(4,20,0)
-- import           Data.List             (foldl')
-- #endif
-- import           Data.List             (foldl1', unzip5, transpose, uncons)
-- import qualified Data.Map              as M
-- import qualified Data.Map.Strict       as Map
-- import           Data.Maybe            (fromMaybe, catMaybes)
-- import qualified Data.Text             as Text
-- import           Data.Default          (Default(..))
-- import           Data.Time.Clock       (UTCTime, getCurrentTime)
-- import           Data.Time.Format      (formatTime, defaultTimeLocale)
-- import           GHC.Natural           (Natural)
-- import           GHC.Stack             (HasCallStack)
-- import           GHC.TypeLits          (KnownNat, type (+))
-- import           GHC.Generics          (Generic)
-- import           System.IO.Unsafe      (unsafePerformIO)
-- import           Type.Reflection       (Typeable, TypeRep, typeRep)
-- import qualified Data.Aeson as Json
-- import           Data.Aeson            ((.=))

-- import           GHC.Conc              (pseq)

-- -- Shockwaves
-- import           Clash.Shockwaves.Internal.Types hiding (Value)
-- import           Clash.Shockwaves.Internal.Translator (getStaticLuts)
-- import           Clash.Shockwaves.Internal.Waveform

-- #ifdef CABAL
-- import           Data.Version          (showVersion)
-- import qualified Paths_clash_shockwaves
-- #endif

-- -- | A clock period in _ns_.
-- type Period   = Int
-- type Changed  = Bool
-- type Value    = (Natural, Natural) -- (Mask, Value)
-- type Width    = Int

-- -- | Serialized TypeRep we need to store for dumpReplayable / replay
-- type TypeRepBS = ByteString

-- -- | A function that adds one or more values to a 'LUTMap'.
-- type AddValue = LUTMap -> LUTMap
-- -- | A map of traces.
-- type TraceMap = Map.Map String (TypeRepBS, Period, Width, [AddValue], [Value])
-- -- | A map of all traces and Shockwaves tables.
-- data Maps     = Maps{signalMap::SignalMap,typeMap::TypeMap,traceMap::TraceMap}
--   deriving (Generic,Default)

-- -- | An alias for JSON data.
-- type JSON = Json.Value

-- -- | Run function on signal only in simulation
-- simOnly :: (s->s) -> s -> s
-- simOnly f sig = if clashSimulation then
--     f sig
--   else sig


-- -- | Check if a signal name already occurs in the trace map.
-- checkUniqueTrace :: SignalName -> Maps -> Maps
-- checkUniqueTrace name m@Maps{traceMap} =
--   if Map.member name traceMap then
--     error $ "Already tracing a signal with the name: '" ++ name ++ "'."
--   else
--     m

-- -- | Add a signal's type to the signal map, and the type's translator to the type map.
-- addSignal :: forall a. Waveform a => SignalName -> Maps -> Maps
-- addSignal name m@Maps{signalMap,typeMap} =
--   if Map.member name signalMap then
--     error $ "Already tracing a signal with the name: '" ++ name ++ "'."
--   else
--     m{signalMap = Map.insert name (typeName @a) signalMap
--     , typeMap = addTypes @a typeMap }


-- -- | Map of traces used by the non-internal trace and dumpvcd functions.
-- maps# :: IORef Maps
-- maps# = unsafePerformIO $ newIORef def
-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE maps# #-}

-- mkTrace
--   :: HasCallStack
--   => BitPack a
--   => NFDataX a
--   => Signal dom a
--   -> [Value]
-- mkTrace signal = sample (unsafeToTup . pack <$> signal)
--  where
--   unsafeToTup (BV mask value) = (mask, value)

-- -- | Trace a single signal. Will emit an error if a signal with the same name
-- -- was previously registered.
-- traceSignal#
--   :: forall dom a
--    . ( BitPack a
--      , NFDataX a
--      , Typeable a
--      , Waveform a )
--   => IORef Maps
--   -- ^ Map to store the trace
--   -> Int
--   -- ^ The associated clock period for the trace
--   -> String
--   -- ^ Name of signal in the VCD output
--   -> Signal dom a
--   -- ^ Signal to trace
--   -> IO (Signal dom a)
-- traceSignal# maps period traceName signal =
--   atomicModifyIORef' maps (\m ->
--     let
--       path = "logic." <> traceName
--       width = snatToNum (SNat @(BitSize a))
--       addTrace m'@Maps{traceMap} = m'{traceMap = Map.insert
--           traceName
--           ( encode (typeRep @a)
--           , period
--           , width
--           , if hasGeneratedLut @a then map ((\f -> maybe id (const $ foldl1 (.) f) $ uncons f) . addValue) $ sample signal else repeat id
--           , mkTrace signal)
--           traceMap }
--     in
--       (   addTrace
--         . addSignal @a path
--         . checkUniqueTrace traceName
--         $ m
--       , signal ) )

-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE traceSignal# #-}

-- -- | Trace a single vector signal: each element in the vector will show up as
-- -- a different trace. If the trace name already exists, this function will emit
-- -- an error.
-- traceVecSignal#
--   :: forall dom n a
--    . ( KnownNat n
--      , BitPack a
--      , NFDataX a
--      , Typeable a
--      , Waveform a )
--   => IORef Maps
--   -- ^ Map to store the traces
--   -> Int
--   -- ^ Associated clock period for the trace
--   -> String
--   -- ^ Name of signal in the VCD output. Will be appended by _0, _1, ..., _n.
--   -> Signal dom (Vec (n+1) a)
--   -- ^ Signal to trace
--   -> IO (Signal dom (Vec (n+1) a))
-- traceVecSignal# maps period vecTraceName (unbundle -> vecSignal) =
--   fmap bundle . sequenceA $
--     Vector.zipWith trace' (iterateI succ (0 :: Int)) vecSignal
--  where
--   trace' i s = traceSignal# maps period (name' i) s
--   name' i    = vecTraceName ++ "_" ++ show i
-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE traceVecSignal# #-}

-- -- | Trace a single signal. Will emit an error if a signal with the same name
-- -- was previously registered.
-- --
-- -- __NB__: Works correctly when creating VCD files from traced signal in
-- -- multi-clock circuits. However 'traceSignal1' might be more convenient to
-- -- use when the domain of your circuit is polymorphic.
-- traceSignal
--   :: forall dom  a
--    . ( KnownDomain dom
--      , BitPack a
--      , NFDataX a
--      , Typeable a
--      , Waveform a )
--   => String
--   -- ^ Name of signal in the VCD output
--   -> Signal dom a
--   -- ^ Signal to trace
--   -> Signal dom a
-- traceSignal traceName = simOnly $ \signal ->
--   case knownDomain @dom of
--     SDomainConfiguration{sPeriod} ->
--       unsafePerformIO $
--         traceSignal# maps# (snatToNum sPeriod) traceName signal
-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE traceSignal #-}

-- -- | Trace a single signal. Will emit an error if a signal with the same name
-- -- was previously registered.
-- --
-- -- __NB__: Associates the traced signal with a clock period of /1/, which
-- -- results in incorrect VCD files when working with circuits that have
-- -- multiple clocks. Use 'traceSignal' when working with circuits that have
-- -- multiple clocks.
-- traceSignal1
--   :: ( BitPack a
--      , NFDataX a
--      , Typeable a
--      , Waveform a )
--   => String
--   -- ^ Name of signal in the VCD output
--   -> Signal dom a
--   -- ^ Signal to trace
--   -> Signal dom a
-- traceSignal1 traceName = simOnly $ \signal ->
--   unsafePerformIO (traceSignal# maps# 1 traceName signal)
-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE traceSignal1 #-}

-- -- | Trace a single vector signal: each element in the vector will show up as
-- -- a different trace. If the trace name already exists, this function will emit
-- -- an error.
-- --
-- -- __NB__: Works correctly when creating VCD files from traced signal in
-- -- multi-clock circuits. However 'traceSignal1' might be more convenient to
-- -- use when the domain of your circuit is polymorphic.
-- traceVecSignal
--   :: forall dom a  n
--    . ( KnownDomain dom
--      , KnownNat n
--      , BitPack a
--      , NFDataX a
--      , Typeable a
--      , Waveform a )
--   => String
--   -- ^ Name of signal in debugging output. Will be appended by _0, _1, ..., _n.
--   -> Signal dom (Vec (n+1) a)
--   -- ^ Signal to trace
--   -> Signal dom (Vec (n+1) a)
-- traceVecSignal traceName = simOnly $ \signal ->
--   case knownDomain @dom of
--     SDomainConfiguration{sPeriod} ->
--       unsafePerformIO $
--         traceVecSignal# maps# (snatToNum sPeriod) traceName signal
-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE traceVecSignal #-}

-- -- | Trace a single vector signal: each element in the vector will show up as
-- -- a different trace. If the trace name already exists, this function will emit
-- -- an error.
-- --
-- -- __NB__: Associates the traced signal with a clock period of /1/, which
-- -- results in incorrect VCD files when working with circuits that have
-- -- multiple clocks. Use 'traceSignal' when working with circuits that have
-- -- multiple clocks.
-- traceVecSignal1
--   :: ( KnownNat n
--      , BitPack a
--      , NFDataX a
--      , Typeable a
--      , Waveform a )
--   => String
--   -- ^ Name of signal in debugging output. Will be appended by _0, _1, ..., _n.
--   -> Signal dom (Vec (n+1) a)
--   -- ^ Signal to trace
--   -> Signal dom (Vec (n+1) a)
-- traceVecSignal1 traceName = simOnly $ \signal ->
--   unsafePerformIO $ traceVecSignal# maps# 1 traceName signal
-- -- See: https://github.com/clash-lang/clash-compiler/pull/2511
-- {-# OPAQUE traceVecSignal1 #-}

-- iso8601Format :: UTCTime -> String
-- iso8601Format = formatTime defaultTimeLocale "%Y-%m-%dT%H:%M:%S"

-- toPeriodMap :: TraceMap -> Map.Map Period [(String, Width, [AddValue], [Value])]
-- toPeriodMap m = foldl' go Map.empty (Map.assocs m)
--   where
--     go periodMap (traceName, (_rep, period, width, addValues, values)) =
--       Map.alter (Just . go') period periodMap
--         where
--           go' = ((traceName, width, addValues, values):) . (fromMaybe [])

-- flattenMap :: Map.Map a [b] -> [(a, b)]
-- flattenMap m = concat [[(a, b) | b <- bs] | (a, bs) <- Map.assocs m]

-- printable :: Char -> Bool
-- printable (ord -> c) = 33 <= c && c <= 126

-- -- | Same as @dumpVCD@, but supplied with a custom tracemap and a custom timestamp
-- dumpVCD##
--   :: (Int, Int)
--   -- ^ (offset, number of samples)
--   -> Maps
--   -> UTCTime
--   -> Either String (Text.Text, JSON)
-- dumpVCD## (offset, cycles) Maps{signalMap,typeMap,traceMap} now
--   | offset < 0 =
--       error $ "dumpVCD: offset was " ++ show offset ++ ", but cannot be negative."
--   | cycles < 0 =
--       error $ "dumpVCD: cycles was " ++ show cycles ++ ", but cannot be negative."
--   | null traceMap =
--       error $ "dumpVCD: no traces found. Extend the given trace names."
--   | (nm:_) <- offensiveNames =
--       Left $ unwords [ "Trace '" ++ nm ++ "' contains"
--                      , "non-printable ASCII characters, which is not"
--                      , "supported by VCD." ]
--   | otherwise =
--       Right ( Text.unlines [ Text.unwords headerDate
--                            , Text.unwords headerVersion
--                            , Text.unwords headerComment
--                            , Text.pack $ unwords headerTimescale
--                            , "$scope module logic $end"
--                            , Text.intercalate "\n" headerWires
--                            , "$upscope $end"
--                            , "$enddefinitions $end"
--                            , "#0"
--                            , "$dumpvars"
--                            , Text.intercalate "\n" initValues
--                            , "$end"
--                            , Text.intercalate "\n" $ catMaybes bodyParts
--                            ]
--             , Json.object  [ "signals" .= signalMap
--                            , "types" .= typeMap
--                            , "luts" .= lutMap
--                            ]
--             )
--  where
--   offensiveNames = filter (any (not . printable)) traceNames

--   labels = map go [1..]
--    where
--     go 0 = ""
--     go n = chr ( 33 + n `mod` l) : go (n `div` l)
--     l = 126-33+1

--   timescale = foldl1' gcd (Map.keys periodMap)
--   periodMap = toPeriodMap traceMap

--   -- Normalize traces until they have the "same" period. That is, assume
--   -- we have two traces; trace A with a period of 20 ps and trace B with
--   -- a period of 40 ps:
--   --
--   --   A: [A1, A2, A3, ...]
--   --   B: [B1, B2, B3, ...]
--   --
--   -- After normalization these look like:
--   --
--   --   A: [A1, A2, A3, A4, A5, A6, ...]
--   --   B: [B1, B1, B2, B2, B3, B3, ...]
--   --
--   -- ..because B is "twice as slow" as A.
--   (periods, traceNames, widths, addValuess, valuess) =
--     unzip5 $ map
--       (\(a, (b, c, d, e)) -> (a, b, c, d, e))
--       (flattenMap periodMap)

--   periods'    = map (`quot` timescale) periods
--   valuess'    = map slice $ zipWith normalize periods' valuess
--   addValuess' = map slice $ zipWith normalize periods' addValuess
  
--   normalize  period (v:values)    = v: concatMap (replicate period) values
--   normalize  _      []            = []
--   slice :: [a] -> [a]
--   slice values = drop offset $ take cycles values

--   staticLuts = Map.fromList $ concatMap getStaticLuts (M.elems typeMap) -- map over the types, collect all LUTs in a map
--   lutMap = foldl (flip ($)) staticLuts $ concat $ addValuess'

--   headerDate       = ["$date", Text.pack $ iso8601Format now, "$end"]

-- #ifdef CABAL
--   clashVer         = "Clash " <> VERSION_clash_prelude <>
--                      " / Shockwaves " <> showVersion Paths_clash_shockwaves.version
-- #else
--   clashVer         = "development version"
-- #endif
--   headerVersion    = ["$version", "Generated by:", Text.pack clashVer , "$end"]
--   headerComment    = ["$comment", "No comment", "$end"]
--   headerTimescale  = ["$timescale", (show timescale) ++ "ps", "$end"]
--   headerWires      = [ Text.unwords $ headerWire w l n
--                      | (w, l, n) <- (zip3 widths labels traceNames)]
--   headerWire w l n = map Text.pack ["$var wire", show w, l, n, "$end"]
--   initValues       = map Text.pack $ zipWith ($) formatters inits

--   formatters = zipWith format widths labels
--   inits = map (maybe (error "dumpVCD##: empty value") fst . uncons) valuess'
--   tails = map changed valuess'

--   -- | Format single value according to VCD spec
--   format :: Width -> String -> Value -> String
--   format 1 label (0,0)   = '0': label <> "\n"
--   format 1 label (0,1)   = '1': label <> "\n"
--   format 1 label (1,_)   = 'x': label <> "\n"
--   format 1 label (mask,val) =
--     error $ "Can't format 1 bit wide value for " ++ show label ++ ": value " ++ show val ++ " and mask " ++ show mask
--   format n label (mask,val) =
--     "b" ++ map digit (reverse [0..n-1]) ++ " " ++ label
--     where
--       digit d = case (testBit mask d, testBit val d) of
--         (False,False) -> '0'
--         (False,True)  -> '1'
--         (True,_)      -> 'x'

--   -- | Given a list of values, return a list of list of bools indicating
--   -- if a value changed. The first value is *not* included in the result.
--   changed :: [Value] -> [(Changed, Value)]
--   changed (s:ss) = zip (zipWith (/=) (s:ss) ss) ss
--   changed []     = []

--   bodyParts :: [Maybe Text.Text]
--   bodyParts = zipWith go [0..] (map bodyPart (Data.List.transpose tails))
--     where
--       go :: Int -> Maybe Text.Text -> Maybe Text.Text
--       go (Text.pack . show -> n) t =
--         let pre = Text.concat ["#", n, "\n"] in
--         fmap (Text.append pre) t

--   bodyPart :: [(Changed, Value)] -> Maybe Text.Text
--   bodyPart values =
--     let formatted  = [(c, f v) | (f, (c,v)) <- zip formatters values]
--         formatted' = map (Text.pack . snd) $ filter fst $ formatted in
--     if null formatted' then Nothing else Just $ Text.intercalate "\n" formatted'

-- -- | Same as @dumpVCD@, but supplied with a custom tracemap
-- dumpVCD#
--   :: NFDataX a
--   => IORef Maps
--   -- ^ Map with collected traces
--   -> (Int, Int)
--   -- ^ (offset, number of samples)
--   -> Signal dom a
--   -- ^ (One of) the output(s) the circuit containing the traces
--   -> [String]
--   -- ^ The names of the traces you definitely want to be dumped to the VCD file
--   -> IO (Either String (Text.Text, JSON))
-- dumpVCD# maps slice signal traceNames = do
--   waitForTraces# maps signal traceNames
--   m <- readIORef maps
--   fmap (dumpVCD## slice m) getCurrentTime

-- -- | Produce a four-state VCD (Value Change Dump) according to IEEE
-- -- 1364-{1995,2001}. This function fails if a trace name contains either
-- -- non-printable or non-VCD characters.
-- --
-- -- Due to lazy evaluation, the created VCD files might not contain all the
-- -- traces you were expecting. You therefore have to provide a list of names
-- -- you definately want to be dumped in the VCD file.
-- --
-- -- For example:
-- --
-- -- @
-- -- vcd <- dumpVCD (0, 100) cntrOut ["main", "sub"]
-- -- @
-- --
-- -- Evaluates /cntrOut/ long enough in order for to guarantee that the @main@,
-- -- and @sub@ traces end up in the generated VCD file.
-- dumpVCD
--   :: NFDataX a
--   => (Int, Int)
--   -- ^ (offset, number of samples)
--   -> Signal dom a
--   -- ^ (One of) the outputs of the circuit containing the traces
--   -> [String]
--   -- ^ The names of the traces you definitely want to be dumped in the VCD file
--   -> IO (Either String (Text.Text, JSON))
-- dumpVCD = dumpVCD# maps#

-- -- | Dump a number of samples to a replayable bytestring.
-- dumpReplayable
--   :: forall a dom
--    . NFDataX a
--   => Int
--   -- ^ Number of samples
--   -> Signal dom a
--   -- ^ (One of) the outputs of the circuit containing the traces
--   -> String
--   -- ^ Name of trace to dump
--   -> IO ByteString
-- dumpReplayable n oSignal traceName = do
--   waitForTraces# maps# oSignal [traceName]
--   replaySignal <- (Map.! traceName) . traceMap <$> readIORef maps#
--   let (tRep, _period, _width, _addValues, samples) = replaySignal
--   pure (ByteStringLazy.concat (tRep : map encode (take n samples)))

-- -- | Take a serialized signal (dumped with @dumpReplayable@) and convert it
-- -- back into a signal. Will error if dumped type does not match requested
-- -- type. The first value in the signal that fails to decode will stop the
-- -- decoding process and yield an error. Not that this always happens if you
-- -- evaluate more values than were originally dumped.
-- replay
--   :: forall a dom n
--    . ( Typeable a
--      , NFDataX a
--      , BitPack a
--      , KnownNat n
--      , n ~ BitSize a )
--   => ByteString
--   -> Either String (Signal dom a)
-- replay bytes0 = samples1
--  where
--   samples1 =
--     case decodeOrFail bytes0 of
--       Left (_, _, err) ->
--         Left ("Failed to decode typeRep. Parser reported:\n\n" ++ err)
--       Right (bytes1, _, _ :: TypeRep a) ->
--         let samples0 = decodeSamples bytes1 in
--         let err = "Failed to decode value in signal. Parser reported:\n\n " in
--         Right (fromList (map (either (error . (err ++)) id) samples0))

-- -- | Helper function of 'replay'. Decodes ByteString to some type with
-- -- BitVector as an intermediate type.
-- decodeSamples
--   :: forall a n
--    . ( BitPack a
--      , KnownNat n
--      , n ~ BitSize a )
--   => ByteString
--   -> [Either String a]
-- decodeSamples bytes0 =
--   case decodeOrFail bytes0 of
--     Left (_, _, err) ->
--       [Left err]
--     Right (bytes1, _, (m, v)) ->
--       (Right (unpack (BV m v))) : decodeSamples bytes1

-- -- | Keep evaluating given signal until all trace names are present.
-- waitForTraces#
--   :: NFDataX a
--   => IORef Maps
--   -- ^ Map with collected traces
--   -> Signal dom a
--   -- ^ (One of) the output(s) the circuit containing the traces
--   -> [String]
--   -- ^ The names of the traces you definitely want to be dumped to the VCD file
--   -> IO ()
-- waitForTraces# maps signal traceNames = do
--   written <- atomicWriteIORef maps def
--   rest <- foldM go (written `pseq` signal) traceNames
--   seq rest (return ())
--  where
--   go (s0 :- ss) nm = do
--     Maps{traceMap=m} <- readIORef maps
--     if Map.member nm m then
--       deepseqX s0 (return ss)
--     else
--       deepseqX
--         s0
--         (go ss nm)

-- {- FOURMOLU_ENABLE -}
