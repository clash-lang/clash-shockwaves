{-# LANGUAGE CPP #-}


module Clash.Shockwaves.Internal.Trace (
  Shockwaves,
  SWTraceMeta(..), SWVcdMeta(..),
  vcdTextJson,
  writeVcdJson,
  processVcdSW,
) where

import Data.Text.IO (writeFile)
import Data.Aeson (Null, ToJSON, writeFileJSON)

import Clash.Time
import Clash.Signal.Trace as T
import Clash.Signal.Internal.Trace
import qualified Clash.Signal.Internal.Trace.Vcd as Vcd

#ifdef CABAL
import Data.Version (showVersion)
import qualified Paths_clash_shockwaves
#endif

data Shockwaves

data SWTraceMeta = TraceMeta
  { typeName :: String
  , addTypes :: TypeMap -> TypeMap
  , hasGeneratedLut :: Bool
  , addLuts :: LutMap -> LutMap
  }

data SWVcdMeta = VcdMeta
  { signals :: SignalMap
  , types :: TypeMap
  , luts :: LutMap
  }
 deriving (ToJSON)

instance (TraceableFor t ClockVal) => TraceSystem Shockwaves where
  type TraceMeta Shockwaves = Maybe SWTraceMeta
  type SimMeta Shockwaves = ()
  type GlobMeta Shockwaves = ()
  type VcdMeta = (SignalMap,TypeMap,LutMap)
  type TraceableFor Shockwaves a = Shockwaves a

  globalDataRef = unsafePerformIO (newIORef gd)
   where
    gd = GlobalData
      { globTraces = Map.empty
      , globFound = []
      , globMessages = []
      , globError = Nothing
      , globFirstRun = True
      , globMeta = emptyGlobMeta @Shockwaves
      }
  {-# OPAQUE globalDataRef #-}

  -- | Metadata when converting a 'Signal' to a 'Trace'.
  traceMeta :: TraceableFor t a => [a] -> TraceMeta t
  traceMeta sig = TraceMeta
    { typeName = typeName @a
    , addTypes = addTypes @a
    , hasGeneratedLut = hasGeneratedLut @a
    , addValue = applyAll . addValueT (translator @a) :: BitList -> LutMap -> LutMap
    }
   where
    applyAll fs = \luts -> foldl (flip ($)) luts fs

  emptyGlobMeta = ()
  fromGlobMeta _ = ()

#ifdef CABAL
  vcdVersion = "Clash " <> VERSION_clash_prelude <>
               " / Shockwaves " <> showVersion Paths_clash_shockwaves.version
#else
  vcdVersion = "development version"
#endif
  vcdProcess = vcdProcessSW

  storeMeta _ = Null
  loadMeta = Nothing


-- Take the time slice and traces, and
vcdProcessSW ::
  VcdTime ->
  (VcdTime,VcdTime,VcdTime) ->
  [(IDCode,String,Trace Shockwaves)] ->
  Either String ([ValueChange],[SimulationCommand],VcdMeta,[String])
vcdProcessSW
    vcdTimeScaleFS
    (vStart,vClockStart,vStop)
    traces
  = Right (initialValues,changes, (signalMap, typeMap, luts), warnings)
 where
  {-
  - group signals by period and whether they need to generate LUTs
  - per period-luts combo, slice:
    - slice based on time
    - take the initial samples
    - compare samples to only get changes
    - when generating luts, also modify the luts for each sample
  -}

  (labels,names,periods,widths,valuess,metas) = unzip6
    $ map (\(l,n,Trace{..}) -> (l,n,period,width,values,meta)) traces

  warnings = mapMaybe
    ( \case
        (_l,n,(.meta) -> Nothing) -> Just $ "No Shockwaves translator for signal " <> n
        _ -> Nothing
    )
    traces

  signalMap = Map.fromList
    $ catMaybe
    $ zipWith (\n tM -> (n,) <$> tM) names
    $ map (.typeName) metas
  typeMap = foldl (flip ($)) M.empty $ mapMaybe ((.addTypes) <$>) metas
  staticLuts = Map.fromList $ concatMap getStaticLuts (M.elems typeMap)

  domains :: [((Period,Bool),([Width],[IDCode],[[Value]]))]
  domains =
    map
      (\traces -> (fst $ unsafeHead traces, unzip3 $ map snd traces))
      $ groupWith fst
      $ zip (zip periods $ map (fromMaybe False . ((.hasGeneratedLut) <$>)) metas)
      $ zip4 widths labels valuess metas

  unsafeHead (x:_) = x
  unsafeHead [] = error "(unreachable) cannot take head of empty list"

  changesPerDomain :: [([ValueChange],[(VcdTime,[ValueChange])])]
  (luts,changesPerDomain) = mapAccumL findChanges staticLuts domains

  (initialValues,changes) = combineChangesPerDom $ changesPerDomain

  -- Find changes in a list of signals with equal period
  findChanges
    :: ((Period,Bool),([Width],[String],[[Value]]))
    -> ([ValueChange],[(VcdTime,[ValueChange])])
  findChanges luts ((period,False),(widths0,labels0,valuess0,_metas0))
    = (luts, findChangesSimple (period,(widths0,labels0,valuess0)))
  findChanges luts ((period,True),(widths0,labels0,valuess0,metas0)) = (luts1, (initial0, samples0))
    where
      addValues = zipWith zip valuess $ map (.addValue) metas0

      --UNCHANGED
      clkEdges :: [VcdTime]
      clkEdges = [vClockStart, vClockStart + vPeriod ..]
       where
        vPeriod = timeInFS period `div` vcdTimeScaleFS

      -- group by clock cycle and add timestamps (the initial value starts at -inf)
      valuessFrom :: [(VcdTime,[Value])]
      valuessFrom = zip (-1000000000000:clkEdges) $ transpose addValuess
        --TODO: minBound, but we're using integers, which are unbounded :/

      -- drop values until we reach the start
      skipStart :: [(VcdTime,[Value])]
      skipStart = map fst $ dropWhile ((<= vStart) . snd) $ zip valuessFrom clkEdges

      ((_,initial), rest) = fromMaybe (error "(unreachable) finite signal") $ uncons skipStart

      samples :: [(VcdTime,[Value])]
      samples = takeWhile ((< vStop) . fst) rest

      filterChanges (_ta,va) (tb,vb) =
        (tb
        , [ (ValueChange w l b, f (uncurry BL b w))
          | (a,b,w,l,f) <- zip5 va vb widths0 labels0 addValuess
          , a /= b
          ] )

      filtered = filter (not . null . snd) $ zipWith filterChanges skipStart samples

      initial0 :: [ValueChange]
      initial0 = zipWith3 ValueChange widths0 labels0 $ map fst initial

      luts0 = foldl (flip ($)) luts $ initial <> concatMap (map snd . snd) filtered

      samples0 :: [(VcdTime,[ValueChange])]
      samples0 = map (second $ map fst) filtered

-- | Create a VCD file for the given traces and simulation configuration, as well as the Shockwaves
-- JSON metadata.
--
-- Zero-width signals are not included, and if `warnZeroWidth` is one, warnings for these signals
-- are returned.
vcdTextJson ::
  Simulation Shockwaves ->
  Either String (Text, Aeson.JSON, [String])
vcdText sim = do
  (v,w) <- vcd sim
  (renderVcd v, toJSON v.meta, w)

-- | Create a VCD file for the given traces and simulation configuration,
-- and write it and the Shockwaves metadata to a file.
--
-- The file name provided is extensionless, i.e. using "traces" will result
-- in the files "traces.vcd" and "traces.json" being created.
--
-- Warnings are printed. Errors if the VCD generation fails.
writeVcdJson ::
  HasCallStack =>
  FilePath ->
  Simulation Shockwaves ->
  IO ()
writeVcdJson file sim = do
  case vcd sim of
    Left e -> withFrozenCallStack $ errorIO e
    Right (vcdFile, warnings) -> do
      let text = renderVcd vcdFile
      mapM_ (hPutStrLn stderr) warnings
      writeFile     (addExtension file "vcd" ) text
      writeFileJSON (addExtension file "json") $ toJSON vcdFile.meta

-- | Trace a 'Signal' without adding Shockwaves metadata about the type.
-- This allows you to trace signals for types that do not have a 'Shockwaves' instance.
traceUntyped ::
  forall dom a.
  KnownDomain dom =>
  T.Traceable a =>
  String ->
  Signal dom a ->
  Signal dom a
traceUntyped name = simOnly $ \sig ->
  unsafePerformIO
    $ atomicModifyIORef'
        (globalDataRef @t)
        (\g -> (Vcd.trace0 @t @dom name (T.toTrace sig){meta=Nothing} g, sig))
{-# OPAQUE trace #-}
