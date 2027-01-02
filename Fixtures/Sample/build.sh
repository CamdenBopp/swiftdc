#!/bin/bash
# Build several variants of the sample fixture for decompiler testing.
set -euo pipefail
cd "$(dirname "$0")"

SWIFTC="xcrun swiftc"
CLANG="xcrun clang"

echo "==> proved body inputs versus opaque-call bounds (build-body-arity.py, -O0/-O2/-Os)"
python3 build-body-arity.py


echo "==> unknown operator operands keep declared arity (operator_arity.swift, all levels)"
$CLANG -arch arm64 -O2 -c operator_arity.c -o operator_arity.o
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name OperatorArity operator_arity.swift operator_arity.o -o libOperatorArity.$level.dylib
done


echo "==> storage shape is not an operator parameter ABI (resilient_operator.swift, all levels)"
python3 build-resilient-operator.py



echo "==> uniqueness results keep their original evaluation (uniqueness_result.swift, all levels)"
for level in Onone O Osize; do
    case "$level" in
        Onone) UNIQUE_RESULT_MODULE=UniquenessResultOnone ;;
        O) UNIQUE_RESULT_MODULE=UniquenessResult ;;
        Osize) UNIQUE_RESULT_MODULE=UniquenessResultSize ;;
    esac
    $SWIFTC -parse-as-library -$level -emit-library -module-name "$UNIQUE_RESULT_MODULE" uniqueness_result.swift -o libUniquenessResult.$level.dylib
done

echo "==> uniqueness object producers keep one evaluation (uniqueness_factory.swift, all levels)"
python3 build-uniqueness-factory.py

echo "==> Objective-C fixture object"
$CLANG -fobjc-arc -O -c sample_objc.m -o sample_objc.o

echo "==> debug (-Onone -g)"
$SWIFTC -DSAMPLE_MAIN -parse-as-library -Onone -g sample.swift sample_objc.o -o sample.debug

echo "==> release (-O)"
$SWIFTC -DSAMPLE_MAIN -parse-as-library -O sample.swift sample_objc.o -o sample.release

echo "==> release, stripped"
cp sample.release sample.stripped
strip -x sample.stripped 2>/dev/null || strip sample.stripped

echo "==> resilient dylib (library evolution), stripped — models a framework"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -module-name Sample sample.swift sample_objc.o -o libSample.dylib
cp libSample.dylib libSample.stripped.dylib
strip -x libSample.stripped.dylib 2>/dev/null || strip libSample.stripped.dylib

echo "==> reconstruction fixture (-Onone -g dylib) — Swift-body recovery cases"
$SWIFTC -parse-as-library -Onone -g -emit-library -module-name Reconstruction reconstruction.swift -o libReconstruction.dylib

echo "==> reconstruction fixture (-O) — optimized/branchless lowerings"
$SWIFTC -parse-as-library -O -emit-library -module-name Reconstruction reconstruction.swift -o libReconstruction.opt.dylib
cp libReconstruction.opt.dylib libReconstruction.opt.stripped.dylib
strip -x libReconstruction.opt.stripped.dylib 2>/dev/null || strip libReconstruction.opt.stripped.dylib
# -Osize turns on LLVM's machine outliner: `OUTLINED_FUNCTION_n` fragments,
# reached by `bl`, that read and write registers outside the calling
# convention. The stripped copy keeps only their LC_FUNCTION_STARTS entries.
$SWIFTC -parse-as-library -Osize -emit-library -module-name Reconstruction reconstruction.swift -o libReconstruction.osize.dylib
cp libReconstruction.osize.dylib libReconstruction.osize.stripped.dylib
strip -x libReconstruction.osize.stripped.dylib 2>/dev/null || strip libReconstruction.osize.stripped.dylib

echo "==> a throw merged into the normal epilogue (mergedthrow.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MergedThrow mergedthrow.swift -o libMergedThrow.opt.dylib

echo "==> loops inside catch handlers (landingpadloop.cpp, -O1)"
xcrun clang++ -arch arm64 -O1 -dynamiclib -undefined dynamic_lookup landingpadloop.cpp -o libLandingPadLoop.dylib

echo "==> a loop the value tracer must converge on (gridsampler.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name GridSampler gridsampler.swift -o libGridSampler.opt.dylib

echo "==> escape markers a loop join derives must stay derived (markeroscillation.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MarkerOscillation markeroscillation.swift -o libMarkerOscillation.opt.dylib

echo "==> branch conditions from ccmp/fcmp and unsigned range checks (conditions.swift, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -module-name Conditions conditions.swift -o libConditions.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name Conditions conditions.swift -o libConditions.osize.dylib

echo "==> Swift literals of 16 bytes or more (largestrings.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name LargeStrings largestrings.swift -o libLargeStrings.opt.dylib

echo "==> indirect tail calls and awaits (indirecttail.c -O2, indirectawait.swift -O)"
xcrun clang -arch arm64 -O2 -dynamiclib indirecttail.c -o libIndirectTail.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name IndirectAwait indirectawait.swift -o libIndirectAwait.opt.dylib

echo "==> sinks without a ret above a detached block: tail call, br, noreturn call, trap (tailcallsinks.c -O2, tailcallsinks.swift -O)"
xcrun clang -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup tailcallsinks.c -o libTailCallSinks.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TailCallSinks tailcallsinks.swift -o libTailCallSinks.opt.dylib

echo "==> C imports with no prototype: a stale result, a forwarded parameter, an entry value (importarity.c -O2, importarity.swift -O)"
xcrun clang -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup importarity.c -o libImportArity.dylib
$SWIFTC -parse-as-library -O -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name ImportArity importarity.swift -o libImportArity.opt.dylib

echo "==> imports with reserved names and no declaration (reservedimport.c, -O2)"
xcrun clang -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup reservedimport.c -o libReservedImport.dylib

echo "==> loops whose state is in registers (loopbody.swift -O, loopregs.s)"
$SWIFTC -parse-as-library -O -emit-library -module-name LoopBody loopbody.swift -o libLoopBody.opt.dylib
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup loopregs.s -o libLoopRegs.dylib

echo "==> a callee with no formals called over the caller's live parameters (noformals.swift, -Osize)"
$SWIFTC -parse-as-library -Osize -emit-library -module-name NoFormals noformals.swift -o libNoFormals.size.dylib

echo "==> a fully specialized callee with no formals whose body calls on with registers it never wrote (noformalsforward.swift, -Osize)"
$SWIFTC -Osize -emit-library -module-name NoFormalsForward noformalsforward.swift -o libNoFormalsForward.size.dylib

echo "==> a pair store that swaps two fields (pairswap.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name PairSwap pairswap.swift -o libPairSwap.opt.dylib

echo "==> a leaf function whose result the tracer cannot hold, and one that returns nothing (leafreturn.s)"
$CLANG -arch arm64 -dynamiclib leafreturn.s -o libLeafReturn.dylib

echo "==> tail branches to outlined fragments that do and do not write x0 (outlinedtail.s)"
$CLANG -arch arm64 -dynamiclib outlinedtail.s -o libOutlinedTail.dylib

echo "==> a signatureless C function ending each path in a tail call of an undeclared callee, and a Swift caller with a signature as the control (tailresult.c, -O2; tailresultswift.swift, -O)"
xcrun clang -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup tailresult.c -o libTailResult.dylib
$SWIFTC -O -emit-library -module-name TailResultSwift tailresultswift.swift -Xlinker -undefined -Xlinker dynamic_lookup -o libTailResultSwift.O.dylib

echo "==> Swift functions whose body ends in a tail call: a String and an Int? forwarded whole, and a generic, a mismatched and a void control (tailvalue.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name TailValue tailvalue.swift -o libTailValue.O.dylib

echo "==> imported instance members whose receiver no layout places: an Array subscript and swapAt, with a String getter and an initializer as controls (unplacedself.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name UnplacedSelf unplacedself.swift -o libUnplacedSelf.Onone.dylib

echo "==> a conditional branch to another function, a tail call on one path: b.gt and cbz, signatureless and under a Swift signature, with an in-function branch as the control (condtail.s)"
$CLANG -arch arm64 -dynamiclib condtail.s -o libCondTail.dylib

echo "==> C functions whose result cannot be spelled: a slot-built bool, a d0 result (creturn.c, -O0 and -O2)"
xcrun clang -arch arm64 -O0 -dynamiclib -undefined dynamic_lookup creturn.c -o libCReturn.O0.dylib
xcrun clang -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup creturn.c -o libCReturn.O2.dylib

echo "==> imported global addressors: no self, no arguments (importedaddressor.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name ImportedAddressor importedaddressor.swift -o libImportedAddressor.opt.dylib

echo "==> audit semantic reductions (auditsemantics.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AuditSemantics auditsemantics.swift -o libAuditSemantics.opt.dylib
$CLANG -arch arm64 -O1 -dynamiclib -framework Foundation auditvoid.m -o libAuditVoid.dylib
$CLANG -arch arm64 -dynamiclib conditionalflags.s -o libConditionalFlags.dylib

echo "==> symbolic addition flags at both widths (addflags.s)"
$CLANG -arch arm64 -dynamiclib addflags.s -o libAddFlags.dylib

for level in Onone O Osize; do
    echo "==> scalar tail-return forwarding (scalartailreturns.swift, -$level)"
    $SWIFTC -$level -emit-library -module-name ScalarTailReturns scalartailreturns.swift -o libScalarTailReturns.$level.dylib
done

for level in Onone O; do
    echo "==> a setter reached through a vtable (setterarity.swift, -$level)"
    $SWIFTC -parse-as-library -$level -emit-library -module-name SetterArity setterarity.swift -o libSetterArity.$level.dylib
done

echo "==> guarded returns across CFG layouts (returnpaths.s)"
$CLANG -arch arm64 -dynamiclib returnpaths.s -o libReturnPaths.dylib

echo "==> scalar extract and immediate rotation (extract.s)"
$CLANG -arch arm64 -dynamiclib extract.s -o libExtract.dylib

echo "==> scalar byte reversal (bytereversal.s)"
$CLANG -arch arm64 -dynamiclib bytereversal.s -o libByteReversal.dylib

echo "==> bitfield moves, extends and negation (bitfield.s)"
$CLANG -arch arm64 -dynamiclib bitfield.s -o libBitfield.dylib
echo "==> memory writes the pseudocode must and must not show (memory_writes.s)"
$CLANG -arch arm64 -dynamiclib memory_writes.s -o libMemoryWrites.dylib
echo "==> narrow integer constants read at their declared type (narrow_constants.swift, -O)"
$SWIFTC -O -emit-library -module-name Narrow narrow_constants.swift -o libNarrowConstants.dylib

echo "==> writes that replace part of a value (partial_writes.s)"
$CLANG -arch arm64 -dynamiclib partial_writes.s -o libPartialWrites.dylib

echo "==> where call results render: bound before the calls they cross (render_order.s)"
$CLANG -arch arm64 -dynamiclib render_order.s -o libRenderOrder.dylib

echo "==> a call bound for its word reads names its self (boundself.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name BoundSelf boundself.swift -o libBoundSelf.opt.dylib

echo "==> fixpoint visiting order: blocks reached late or through unmodelled edges (fixpoint_order.s)"
$CLANG -arch arm64 -dynamiclib fixpoint_order.s -o libFixpointOrder.dylib

echo "==> callee-saved registers clobbered through nested and tail calls (preserve_calls.s)"
$CLANG -arch arm64 -dynamiclib preserve_calls.s -o libPreserveCalls.dylib

echo "==> untracked callee stores and disjoint async context controls (unknown_callee_store*, O0/O2/Os)"
python3 build-unknown-callee-store.py

echo "==> x8 scratch entries and genuine Swift/ObjC result ABIs (x8_entry*, all levels)"
python3 build-x8-entry.py

echo "==> plain-name Swift error ABI and real system C controls (plain_error_*, all levels)"
python3 build-plain-error-abi.py

echo "==> GP/FP inputs forwarded through ordinary BL wrappers (call_forward_inputs.s, native O0/O2/Os)"
$CLANG -arch arm64 -dynamiclib call_forward_inputs.s -o libCallForwardInputs.dylib
cp libCallForwardInputs.dylib libCallForwardInputs.stripped.dylib
strip -x libCallForwardInputs.stripped.dylib
for level in O0 O2 Os; do
    $CLANG -arch arm64 -$level call_forward_inputs_native.c call_forward_inputs.s -o bl-call-input-$level-oracle
    ./bl-call-input-$level-oracle
done

echo "==> unwritten GP/FP banks across effectful outlined helpers (outlined_results.s)"
$CLANG -arch arm64 -dynamiclib outlined_results.s -o libOutlinedResults.dylib
cp libOutlinedResults.dylib libOutlinedResults.stripped.dylib
strip -x libOutlinedResults.stripped.dylib
$CLANG -arch arm64 -O2 outlined_results_native.c outlined_results.s -o outlined_results_native

echo "==> an inlined outlined fragment that moves x29 before an x21 reload (outlined_frame.s)"
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup outlined_frame.s -o libOutlinedFrame.dylib

echo "==> a String result's second word copied into x20 before a call (string_high_receiver.s)"
$CLANG -arch arm64 -dynamiclib string_high_receiver.s -o libStringHighReceiver.dylib -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore

echo "==> body-bounded calls whose callees leave some registers unread (body_reads.s)"
$CLANG -arch arm64 -dynamiclib body_reads.s -o libBodyReads.dylib

echo "==> a clobber inside a switch case, and a switch callee that takes nothing (switch_clobbers.s; switchsummary.c, -O2)"
$CLANG -arch arm64 -dynamiclib switch_clobbers.s -o libSwitchClobbers.dylib
$CLANG -O2 -dynamiclib switchsummary.c -o libSwitchSummary.dylib

echo "==> loops whose header learns a fact only over the back edge (loopescape.c, -O0)"
$CLANG -O0 -dynamiclib loopescape.c -o libLoopEscape.dylib

echo "==> a tail call through self's vtable that resolves into its own function (selftail.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SelfTail selftail.swift -o libSelfTail.opt.dylib

echo "==> a general register replicated into two- and four-lane vectors (dup_lanes.c, -O2)"
$CLANG -O2 -dynamiclib dup_lanes.c -o libDupLanes.dylib

echo "==> a signatureless C function passing its own argument to an int parameter (narrowpass.c, -O0 and -O2)"
$CLANG -arch arm64 -O0 -dynamiclib narrowpass.c -o libNarrowPass.O0.dylib
$CLANG -arch arm64 -O2 -dynamiclib narrowpass.c -o libNarrowPass.dylib

echo "==> calls through function pointers in writable and read-only-after-fixup data (writablepointer.c, -O2)"
$CLANG -arch arm64 -O2 -dynamiclib writablepointer.c -o libWritablePointer.dylib

echo "==> pointers bound in loader-owned sections of a writable __DATA (writable_tables.m, -O1, -no_data_const)"
$CLANG -arch arm64 -O1 -fobjc-arc -dynamiclib -framework Foundation -Wl,-no_data_const writable_tables.m -o libWritableTables.dylib

echo "==> known-arity calls whose operands are all untracked (untracked_args.c, -O0 and -O2)"
$CLANG -O0 -dynamiclib untracked_args.c -o libUntrackedArgs.dylib
$CLANG -O2 -dynamiclib untracked_args.c -o libUntrackedArgs.opt.dylib

echo "==> known C arities that disagreed with their headers, and entry points that take nothing (known_arity.c, -O0 and -O2; forcedtry.swift, -Onone and -O)"
$CLANG -O0 -dynamiclib -lobjc known_arity.c -o libKnownArity.dylib
$CLANG -O2 -dynamiclib -lobjc known_arity.c -o libKnownArity.opt.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name ForcedTry forcedtry.swift -o libForcedTry.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ForcedTry forcedtry.swift -o libForcedTry.opt.dylib

echo "==> string literals that read as notes once split at two spaces (notetext.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name NoteText notetext.swift -o libNoteText.opt.dylib

echo "==> a pure unmodelled scalar return (unknownreturn.swift, -O)"
$SWIFTC -O -emit-library -module-name UnknownReturn unknownreturn.swift -o libUnknownReturn.dylib

echo "==> callee-save stack-byte overlap (abi_saved_slots.s)"
$CLANG -arch arm64 -dynamiclib abi_saved_slots.s -o libABISavedSlots.dylib -Wl,-install_name,@rpath/libABISavedSlots.dylib

echo "==> escaped save-area pointer aliases (abi_escaped_saves.s)"
$CLANG -arch arm64 -dynamiclib abi_escaped_saves.s -o libABIEscapedSaves.dylib

echo "==> caller-owned save slots and straddling writes (abi_frame_ownership.s)"
$CLANG -arch arm64 -dynamiclib abi_frame_ownership.s -o libABIFrameOwnership.dylib

echo "==> async pointer aliases and unaccounted memory writes (async_alias_escape.s)"
$CLANG -arch arm64 -dynamiclib async_alias_escape.s -o libAsyncAliasEscape.dylib

echo "==> async context load/store chronology (async_slot_chronology.s)"
$CLANG -arch arm64 -dynamiclib async_slot_chronology.s -o libAsyncSlotChronology.dylib

echo "==> async context writes through unknown aliases (async_memory_effects.s)"
$CLANG -arch arm64 -dynamiclib async_memory_effects.s -o libAsyncMemoryEffects.dylib

echo "==> explicit Swift error/value exit proofs (error_exit_controls.s)"
$CLANG -arch arm64 -dynamiclib error_exit_controls.s -o libErrorExitControls.dylib

echo "==> async context slots across calls (async_call_effects.s) — escaped and interior context pointers"
$CLANG -arch arm64 -dynamiclib async_call_effects.s -o libAsyncCallEffects.dylib

echo "==> whole-context reach from interior pointers (async_interior_reach.s)"
$CLANG -arch arm64 -dynamiclib async_interior_reach.s -o libAsyncInteriorReach.dylib

echo "==> typed async status at a proved parent jump (async_merged_exit.s) — merged, success and error"
ASYNC_MERGE_SWIFT_LIB=$($SWIFTC -print-target-info | python3 -c 'import json,sys; print(json.load(sys.stdin)["paths"]["runtimeLibraryPaths"][0])')
$CLANG -arch arm64 -dynamiclib -x assembler-with-cpp async_merged_exit.s -L "$ASYNC_MERGE_SWIFT_LIB" -lswift_Concurrency -o libAsyncMergedExit.dylib
$CLANG -arch arm64 -dynamiclib -x assembler-with-cpp async_merged_exit.s -DFIXED_STATUS=0 -L "$ASYNC_MERGE_SWIFT_LIB" -lswift_Concurrency -o libAsyncMergedExit.success.dylib
$CLANG -arch arm64 -dynamiclib -x assembler-with-cpp async_merged_exit.s -DFIXED_STATUS=1 -L "$ASYNC_MERGE_SWIFT_LIB" -lswift_Concurrency -o libAsyncMergedExit.error.dylib

echo "==> frame slots reachable through escaped addresses (frame_escape_controls.s)"
$CLANG -arch arm64 -dynamiclib frame_escape_controls.s -o libFrameEscapeControls.dylib

echo "==> a stack address exported to a global, then written by a call (stackcalleffects.swift, -Onone/-O/-Osize)"
$SWIFTC -parse-as-library -Onone -g -emit-library -module-name StackCallEffects stackcalleffects.swift -o libStackCallEffects.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name StackCallEffects stackcalleffects.swift -o libStackCallEffects.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name StackCallEffects stackcalleffects.swift -o libStackCallEffects.osize.dylib

echo "==> hardened jump-table bounds (jump_table_bounds.s) — index widths and call-clobbered NZCV"
$CLANG -arch arm64 -dynamiclib jump_table_bounds.s -o libJumpTableBounds.dylib

echo "==> a switch case exits its enclosing loop (loopswitch.s)"
$CLANG -arch arm64 -dynamiclib loopswitch.s -o libLoopSwitch.dylib

echo "==> dependent select flow and non-address-order layout (selectflow.s)"
$CLANG -arch arm64 -dynamiclib selectflow.s -o libSelectFlow.dylib

echo "==> frame fact storage controls: overlapping copies, metadata joins and component budget (frame_fact_store.s)"
$CLANG -arch arm64 -dynamiclib frame_fact_store.s -o libFrameFactStore.dylib

echo "==> register-frame facts: copies, pair offsets and pre/post writeback (frame_register_model.s)"
$CLANG -arch arm64 -dynamiclib frame_register_model.s -o libFrameRegisterModel.dylib

echo "==> frame layout aliases: an interior address does not bound an escaped write (frame_layout_alias.s)"
$CLANG -arch arm64 -dynamiclib frame_layout_alias.s -o libFrameLayoutAlias.dylib

echo "==> objc_retain_xN stubs (retainregister.swift, -O, arm64 iOS simulator)"
$SWIFTC -O -emit-library -module-name RetainRegister -target arm64-apple-ios17.0-simulator \
    -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" retainregister.swift -o libRetainRegister.sim.dylib

echo "==> a rethrow after a cleanup call (rethrowcleanup.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name RethrowCleanup rethrowcleanup.swift -o libRethrowCleanup.opt.dylib

echo "==> 32-bit flag, select and shift probes (widthflags.s, generated by widthflags.swift)"
$CLANG -arch arm64 -dynamiclib widthflags.s -o libWidthFlagProbes.dylib

echo "==> raw scalar FMOV width probes (fp_wide_raw.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -march=armv8.2-a+fp16 -dynamiclib fp_wide_raw.s -o libFPWideRaw.dylib

echo "==> exact Float32 field read after sign extension (LoadBits.swift, load_bits.s)"
(
    load_bits_tmp=$(mktemp -d)
    trap 'rm -f "$load_bits_tmp/load_bits.o"; rmdir "$load_bits_tmp"' EXIT
    $CLANG -target arm64-apple-macosx15.0 -c load_bits.s -o "$load_bits_tmp/load_bits.o"
    load_bits_sdk=$(xcrun --sdk macosx --show-sdk-path)
    for level in Onone O Osize; do
        load_bits_output="libLoadBits.$level.dylib"
        if [[ "$level" == O ]]; then
            load_bits_output=libLoadBits.dylib
        fi
        echo "==> exact Float32 field reads (LoadBits.swift + load_bits.s, -$level)"
        $SWIFTC -target arm64-apple-macosx15.0 -sdk "$load_bits_sdk" \
            "-$level" -swift-version 6 -module-name LoadBits -parse-as-library -emit-library \
            LoadBits.swift "$load_bits_tmp/load_bits.o" -o "$load_bits_output"
    done
)

echo "==> whole-field scalar loads and native return views (SignedSelfLoad.swift, signed_self_load.s)"
(
    signed_self_load_tmp=$(mktemp -d)
    trap 'rm -f "$signed_self_load_tmp/signed_self_load.o"; rmdir "$signed_self_load_tmp"' EXIT
    $CLANG -target arm64-apple-macosx15.0 -c signed_self_load.s -o "$signed_self_load_tmp/signed_self_load.o"
    signed_self_load_sdk=$(xcrun --sdk macosx --show-sdk-path)
    for level in Onone O Osize; do
        echo "==> signed self loads (SignedSelfLoad.swift + signed_self_load.s, -$level)"
        $SWIFTC -target arm64-apple-macosx15.0 -sdk "$signed_self_load_sdk" \
            "-$level" -swift-version 6 -module-name SignedSelfLoad -parse-as-library -emit-library \
            SignedSelfLoad.swift "$signed_self_load_tmp/signed_self_load.o" -o "libSignedSelfLoad.$level.dylib"
    done
)

echo "==> symbolic flag conditions at both widths (flagwidth.s, generated by flagwidth.swift)"
$CLANG -arch arm64 -dynamiclib flagwidth.s -o libFlagWidthProbes.dylib

echo "==> shifted ANDS destination/source overlap probes (andsoverlap.s, generated by andsoverlap.py)"
$CLANG -arch arm64 -dynamiclib andsoverlap.s -o libANDSOverlap.dylib

echo "==> callee-saved vector low-lane preservation (vectorcalleepreservation.s)"
$CLANG -arch arm64 -dynamiclib vectorcalleepreservation.s -o libVectorPreservation.dylib

echo "==> an awaited typed-throws callee (typedthrowsawait.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name TypedThrowsAwait typedthrowsawait.swift -o libTypedThrowsAwait.opt.dylib

echo "==> an await whose continuation is the funclet that issues it: a rotated loop (awaitselfresume.swift, -Onone and -O)"
for opt in Onone O; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name AwaitSelfResume awaitselfresume.swift -o libAwaitSelfResume.$opt.dylib
done

echo "==> an awaited typed-throws callee with no hop after it: the resume opens on the x20 test (typedawaitedge.swift, -Onone, -O and -Osize)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name TypedAwaitEdge typedawaitedge.swift -o libTypedAwaitEdge.$opt.dylib
done

echo "==> awaits whose result is not in x0 alone: generic, 5-word, String, Int?, Task.value, async let (awaitresults.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitResults awaitresults.swift -o libAwaitResults.opt.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name AwaitResults awaitresults.swift -o libAwaitResults.onone.dylib

echo "==> closed async startup operands (closed_await_hop.swift, -O)"
$SWIFTC -target arm64-apple-macosx15.0 -swift-version 6 -parse-as-library -O -module-name ClosedAwaitHop closed_await_hop.swift -o closed-await-hop-oracle

echo "==> a value struct's Int64 and UInt64 fields in registers (int64fields.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name Int64Fields int64fields.swift -o libInt64Fields.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name Int64Fields int64fields.swift -o libInt64Fields.onone.dylib

echo "==> subset tests lowered to bics (optionsubset.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name OptionSubset optionsubset.swift -o libOptionSubset.dylib

echo "==> a metatype passed as a source argument (metatypeformals.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name MetatypeFormals metatypeformals.swift -o libMetatypeFormals.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name MetatypeFormals metatypeformals.swift -o libMetatypeFormals.onone.dylib

echo "==> cast targets with a parenthesis or a generic parameter (casttargets.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name CastTargets casttargets.swift -o libCastTargets.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name CastTargets casttargets.swift -o libCastTargets.onone.dylib

echo "==> a throw that shares its exit block with the return (deferthrow.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name DeferThrow deferthrow.swift -o libDeferThrow.dylib

echo "==> a tail branch into a body that keeps x0 but may trap or loop (traptail.swift, -O, stripped)"
$SWIFTC -parse-as-library -O -emit-library -module-name TrapTail traptail.swift -o libTrapTail.dylib
cp libTrapTail.dylib libTrapTail.stripped.dylib
strip -x libTrapTail.stripped.dylib 2>/dev/null || strip libTrapTail.stripped.dylib

echo "==> accessors of function-typed storage, and a subscript as the control (functionstorage.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name FunctionStorage functionstorage.swift -o libFunctionStorage.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name FunctionStorage functionstorage.swift -o libFunctionStorage.onone.dylib

echo "==> a field read on both sides of an in-image twin of an access marker (accesstwin.swift + accesstwin.c, -O and -Onone)"
$CLANG -O2 -c accesstwin.c -o accesstwin.o
$SWIFTC -suppress-warnings -enforce-exclusivity=unchecked -parse-as-library -O -emit-library -module-name AccessTwin accesstwin.swift accesstwin.o -o libAccessTwin.dylib
$SWIFTC -suppress-warnings -enforce-exclusivity=unchecked -parse-as-library -Onone -emit-library -module-name AccessTwin accesstwin.swift accesstwin.o -o libAccessTwin.onone.dylib
rm -f accesstwin.o

echo "==> throwing functions that call returning lookalikes of the error runtime (errorlookalike.s + errorlookalike.c, -O2)"
$CLANG -O2 -dynamiclib errorlookalike.c errorlookalike.s -o libErrorLookalike.dylib

echo "==> the throw hook on one path only (hookpath.s, linked against libswiftCore)"
$CLANG -dynamiclib hookpath.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libHookPath.dylib

echo "==> stubs shaped like selector stubs that do not send (selectorstubshape.s)"
$CLANG -arch arm64 -dynamiclib selectorstubshape.s -o libSelectorStubShape.dylib

echo "==> a message whose selector the receiver's class inherits (inheritedsend.m, -O1)"
$CLANG -arch arm64 -O1 -fobjc-arc -dynamiclib -framework Foundation inheritedsend.m -o libInheritedSend.dylib
echo "==> an ordinary IMP with a method's symbol name and no method-list record (lateimp.m, -O1)"
$CLANG -O1 -fobjc-arc -dynamiclib -framework Foundation lateimp.m -o libLateIMP.dylib

echo "==> the sprint fixtures run natively: what each call returned, threw, trapped or hung (sprintnative.c)"
$CLANG -O1 -fobjc-arc -framework Foundation sprintnative.c -o sprint-native-oracle

echo "==> callees that store above their entry sp, directly and through a call (framereach.s)"
$CLANG -arch arm64 -dynamiclib framereach.s -o libFrameReach.dylib

echo "==> nested Optional results stay in registers until a tag makes a fifth piece (optionalnesting.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name OptionalNesting optionalnesting.swift -o libOptionalNesting.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name OptionalNesting optionalnesting.swift -o libOptionalNesting.onone.dylib

echo "==> a float between two integers of one 8-byte chunk keeps them in separate registers (fpbarrierpieces.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name FPBarrierPieces fpbarrierpieces.swift -o libFPBarrierPieces.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name FPBarrierPieces fpbarrierpieces.swift -o libFPBarrierPieces.onone.dylib

echo "==> callers of a callee whose result is Never: no value after the call is its result (nosuccess.swift, all levels)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name NoSuccess nosuccess.swift -o libNoSuccess.$level.dylib
done

echo "==> the same callers in the shapes that read x0 after the call, by hand (no_success.s)"
$CLANG -arch arm64 -dynamiclib no_success.s -o libNoSuccessAsm.dylib

echo "==> the address of a local as a stack argument past a padding word, past sixteen words, and packed (stackhole.s)"
$CLANG -arch arm64 -dynamiclib stackhole.s -o libStackHole.dylib

echo "==> a callee-saved register stored and never loaded back, reached through a relay (spill_carry.s)"
$CLANG -arch arm64 -dynamiclib spill_carry.s -o libSpillCarry.dylib

echo "==> a typed error is in x0 only beside a direct result: direct controls, and indirect results with x0 poisoned (errorcarrier.swift + errorcarrier.s, -Onone/-O/-Osize)"
$CLANG -arch arm64 -c errorcarrier.s -o errorcarrier.o
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name ErrorCarrier errorcarrier.swift errorcarrier.o -o libErrorCarrier.$level.dylib
done
rm -f errorcarrier.o

echo "==> x0 on the error edge of a typed-throwing call is the error, never the result (typedcatch.swift, -Onone, -O)"
for level in Onone O; do
    $SWIFTC -$level -parse-as-library -emit-library -module-name TypedCatch typedcatch.swift -o libTypedCatch.$level.dylib
done

echo "==> instructions past a Cortex-A72 that the emulator must run: LSE, pointer authentication, fjcvtzs (emucpu.s)"
$CLANG -arch arm64 -march=armv8.5-a -dynamiclib emucpu.s -o libEmuCPU.dylib

echo "==> what the emulator must get right about an image and about runs: fixups, clean starts, calls out (emuimage.s)"
$CLANG -arch arm64 -dynamiclib emuimage.s -lobjc -o libEmuImage.dylib
# The same image with the older bind opcodes in place of chained fixups.
$CLANG -arch arm64 -dynamiclib emuimage.s -lobjc -Wl,-no_fixup_chains -o libEmuImage.opcodes.dylib

echo "==> four more families, each function's result weighing what it was passed or which path it took: structs and tuples in registers (structfamily.swift), enums and Optionals (enumfam.swift, enumfam_big.swift), errors (f3errors.swift), closures (f4support.swift, f4closures.swift), classes and dispatch (f6classes.swift); -Onone, -O and -Osize"
for FAMILY_LEVEL in Onone O Osize; do
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -module-name StructFamily structfamily.swift -o libStructFamily.$FAMILY_LEVEL.dylib
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -module-name EnumFam enumfam.swift enumfam_big.swift -o libEnumFam.$FAMILY_LEVEL.dylib
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -module-name F3Errors f3errors.swift -o libF3Errors.$FAMILY_LEVEL.dylib
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -module-name F4 f4support.swift f4closures.swift -o libF4.$FAMILY_LEVEL.dylib
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -module-name F6 f6classes.swift -o libF6Classes.$FAMILY_LEVEL.dylib
done

echo "==> a family of generics and existentials in two images, the library and its user (genexlib.swift, genexuse.swift; -Onone, -O and -Osize)"
for FAMILY_LEVEL in Onone O Osize; do
    GENEX_MODULES=$(mktemp -d)
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -emit-module -module-name GenExLib \
        -emit-module-path "$GENEX_MODULES/GenExLib.swiftmodule" \
        -Xlinker -install_name -Xlinker @rpath/libGenExLib.$FAMILY_LEVEL.dylib \
        genexlib.swift -o libGenExLib.$FAMILY_LEVEL.dylib
    $SWIFTC -parse-as-library -$FAMILY_LEVEL -emit-library -module-name GenExUse \
        -I "$GENEX_MODULES" -L . -lGenExLib.$FAMILY_LEVEL -Xlinker -rpath -Xlinker @loader_path \
        genexuse.swift -o libGenExUse.$FAMILY_LEVEL.dylib
    rm -rf "$GENEX_MODULES"
done

echo "==> a family of branch conditions, arithmetic idioms and loops, each function's result naming its path (cfa.swift, -Onone, -O and -Osize)"
for CFA_LEVEL in Onone O Osize; do
    $SWIFTC -parse-as-library -$CFA_LEVEL -emit-library -module-name CFA cfa.swift -o libCFA.$CFA_LEVEL.dylib
done

echo "==> two conditional class casts in a row, the second accessor's request the first cast's nil (castchainkit.swift, castchainclient.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name CastChainKit castchainkit.swift -o libCastChainKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CastChainClient castchainclient.swift -I . -L . -lCastChainKit -o libCastChainClient.dylib

echo "==> members an extension adds, called on an opened existential and on a value (extensionmemberkit.swift, extensionmemberclient.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name ExtensionMemberKit extensionmemberkit.swift -o libExtensionMemberKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ExtensionMemberClient extensionmemberclient.swift -I . -L . -lExtensionMemberKit -o libExtensionMemberClient.dylib

echo "==> a generic free function of another image called with a caller's value in x20, beside a generic method (freegenerickit.swift, freegenericclient.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name FreeGenericKit freegenerickit.swift -o libFreeGenericKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name FreeGenericClient freegenericclient.swift -I . -L . -lFreeGenericKit -o libFreeGenericClient.dylib

echo "==> an imported type metadata accessor reached with the caller's formals still in x1 and x2 (metaaccessorkit.swift, metaaccessorclient.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name MetaAccessorKit metaaccessorkit.swift -o libMetaAccessorKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name MetaAccessorClient metaaccessorclient.swift -I . -L . -lMetaAccessorKit -o libMetaAccessorClient.dylib

echo "==> a standard library getter whose self is a float: nothing in the integer registers is its argument (bitpatterngetters.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name BitPatternGetters bitpatterngetters.swift -o libBitPatternGetters.onone.dylib

echo "==> an existential metatype is a metadata pointer and a table per protocol, and the fifth word goes through x8 (existentialmetatypes.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name ExistentialMetatypes existentialmetatypes.swift -o libExistentialMetatypes.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name ExistentialMetatypes existentialmetatypes.swift -o libExistentialMetatypes.onone.dylib

echo "==> callers of those makers from another image, where the maker has no body (existentialmetatypes_client.swift, existentialmetatypes_stale.s, -O and -Onone)"
$CLANG -arch arm64 -c existentialmetatypes_stale.s -o existentialmetatypes_stale.o
$SWIFTC -parse-as-library -O -emit-library -module-name ExistentialMetatypesClient existentialmetatypes_client.swift existentialmetatypes_stale.o -I . -L . -lExistentialMetatypes -o libExistentialMetatypesClient.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name ExistentialMetatypesClient existentialmetatypes_client.swift existentialmetatypes_stale.o -I . -L . -lExistentialMetatypes -o libExistentialMetatypesClient.onone.dylib
rm -f existentialmetatypes_stale.o

echo "==> x0 read after an in-image twin of a void runtime entry point (voidruntimetwin.s + voidruntimetwin.c, -O2)"
$CLANG -arch arm64 -O2 -dynamiclib voidruntimetwin.c voidruntimetwin.s -o libVoidRuntimeTwin.dylib

echo "==> callers of an in-image function named swift_willThrow that reads x0 (willthrowtwin.s + willthrowtwin.c, -O2)"
$CLANG -arch arm64 -O2 -dynamiclib willthrowtwin.c willthrowtwin.s -o libWillThrowTwin.dylib

echo "==> a result buffer across calls named like runtime entries, by declared result and by provider (resultrole.swift + .s + resultroleprovider.c, -O)"
$CLANG -arch arm64 -O2 -dynamiclib resultroleprovider.c -install_name @rpath/libResultRoleProvider.dylib -o libResultRoleProvider.dylib
$CLANG -arch arm64 -c resultrole.s -o resultrole.o
$SWIFTC -parse-as-library -O -emit-library -module-name ResultRole resultrole.swift resultrole.o -L . -lResultRoleProvider -lobjc -o libResultRole.dylib
rm -f resultrole.o

echo "==> enum-only value-witness slots need a table proven an enum's (enum_slot_evidence.s; links libswiftCore for the metadata binds and accessors)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib enum_slot_evidence.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libEnumSlotEvidence.dylib

echo "==> a resilient enum's witnesses beside the word past a struct's and a class's table (enumslotkit.swift -O resilient; enumslotclient.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -emit-module -module-name EnumSlotKit enumslotkit.swift -o libEnumSlotKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name EnumSlotClient enumslotclient.swift -I . -L . -lEnumSlotKit -o libEnumSlotClient.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name EnumSlotClient enumslotclient.swift -I . -L . -lEnumSlotKit -o libEnumSlotClient.Onone.dylib

echo "==> super calls into a resilient class through its method lookup function and descriptors, with hand-assembled mismatched metadata, descriptor and lookup (superkit.swift -O resilient; superclient.swift -Onone, -O, -Osize; superneg.s)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -emit-module -module-name SuperKit superkit.swift -o libSuperKit.dylib
for opt in Onone O Osize; do
    $SWIFTC -parse-as-library -$opt -emit-library -module-name SuperClient superclient.swift -I . -L . -lSuperKit -o libSuperClient.$opt.dylib
done
$CLANG -arch arm64 -dynamiclib superneg.s -L . -lSuperKit -o libSuperNeg.dylib

echo "==> a witness call in a body function merging shares between an any P and an any R caller, and a body of its own (mergedwitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MergedWitness mergedwitness.swift -o libMergedWitness.dylib

echo "==> calls through each table of a protocol-composition existential, written out of canonical order, with class-bound and ObjC mixtures and an imported member (existcomp.swift, existcompkit.swift, -Onone, -O, -Osize)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name AAKit existcompkit.swift -o libExistCompKit.dylib
for opt in Onone O Osize; do
    $SWIFTC -parse-as-library -$opt -emit-library -module-name ExistComp existcomp.swift -I . -L . -lExistCompKit \
        -Xlinker -rpath -Xlinker @loader_path -o libExistComp.$opt.dylib
done

echo "==> a context slot across an awaited child that follows its Parent word, a child that does not, and an executor hop (async_child_seed.s)"
$CLANG -arch arm64 -dynamiclib async_child_seed.s -L "$ASYNC_MERGE_SWIFT_LIB" -lswift_Concurrency -o libAsyncChildSeed.dylib

echo "==> an awaited leaf child handed the caller's slot address, one that writes only its own stack and context, and one that runs dc zva (async_leaf_await.s)"
$CLANG -arch arm64 -dynamiclib async_leaf_await.s -L "$ASYNC_MERGE_SWIFT_LIB" -lswift_Concurrency -o libAsyncLeafAwait.dylib

echo "==> awaits of leaf async functions: child headers and the frame record's context word decline no chain (awaitleafslot.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitLeafSlot awaitleafslot.swift -o libAwaitLeafSlot.opt.dylib

echo "==> x22 at a call to an imported callee, directly or through a veneer in the image: an async signature takes the context, any other name does not (async_edge_role.s, async_edge_role_provider.s)"
$CLANG -arch arm64 -dynamiclib async_edge_role_provider.s \
    -Wl,-install_name,@rpath/libAsyncEdgeRoleProvider.dylib -o libAsyncEdgeRoleProvider.dylib
$CLANG -arch arm64 -dynamiclib async_edge_role.s -L. -lAsyncEdgeRoleProvider -Wl,-rpath,@loader_path -o libAsyncEdgeRole.dylib

echo "==> a function value passed between two integers (thickfunction.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ThickFunction thickfunction.swift -o libThickFunction.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ThickFunction thickfunction.swift -o libThickFunction.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ThickFunction thickfunction.swift -o libThickFunction.size.dylib

echo "==> a narrow C result by its declared width, and callers bound to another provider (cresultwidth.swift, cresultwidthtwin.swift, cresultwidthkit.c; -Onone, -O and -Osize)"
$CLANG -O2 -dynamiclib cresultwidthkit.c -Wl,-install_name,@rpath/libCResultWidthKit.dylib -o libCResultWidthKit.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name CResultWidth cresultwidth.swift -o libCResultWidth.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CResultWidth cresultwidth.swift -o libCResultWidth.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name CResultWidth cresultwidth.swift -o libCResultWidth.size.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name CResultTwin cresultwidthtwin.swift -L. -lCResultWidthKit -o libCResultTwin.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CResultTwin cresultwidthtwin.swift -L. -lCResultWidthKit -o libCResultTwin.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name CResultTwin cresultwidthtwin.swift -L. -lCResultWidthKit -o libCResultTwin.size.dylib

echo "==> a Float16 result widened for a C double, and a pair's first field (halfforward.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name HalfForward halfforward.swift -o libHalfForward.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name HalfForward halfforward.swift -o libHalfForward.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name HalfForward halfforward.swift -o libHalfForward.size.dylib

echo "==> a returned function value called through its code and context words (thickresult.swift + .s, -Onone, -O and -Osize)"
THICK_RESULT_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c thickresult.s -o "$THICK_RESULT_TMP/entry.o"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ThickResult thickresult.swift "$THICK_RESULT_TMP/entry.o" -o libThickResult.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ThickResult thickresult.swift "$THICK_RESULT_TMP/entry.o" -o libThickResult.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ThickResult thickresult.swift "$THICK_RESULT_TMP/entry.o" -o libThickResult.size.dylib
rm -rf "$THICK_RESULT_TMP"

echo "==> a runtime call that never returns, and the same names bound to a library whose functions return (terminalcall.s, terminalcallkit.c; hand-written)"
$CLANG -O2 -mmacosx-version-min=15.0 -dynamiclib terminalcallkit.c -Wl,-install_name,@rpath/libTerminalCallKit.dylib -o libTerminalCallKit.dylib
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib terminalcall.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libTerminalCall.dylib
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib terminalcall.s -L. -lTerminalCallKit -o libTerminalCallShadow.dylib

echo "==> a C call the SDK declares never to return, direct and through a .cold outline, and the same names bound to a library whose functions return (cnoreturn.c, cnoreturnkit.c, -O2; cnoreturnslot.s and cnoreturnbody.s hand-written)"
$CLANG -O2 -fno-builtin -w -mmacosx-version-min=15.0 -dynamiclib cnoreturnkit.c -Wl,-install_name,@rpath/libCNoReturnKit.dylib -o libCNoReturnKit.dylib
$CLANG -O2 -mmacosx-version-min=15.0 -c cnoreturn.c -o cnoreturn.o
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib cnoreturn.o cnoreturnslot.s cnoreturnbody.s -undefined dynamic_lookup -o libCNoReturn.dylib
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib cnoreturn.o cnoreturnslot.s cnoreturnbody.s -L. -lCNoReturnKit -o libCNoReturnShadow.dylib
rm -f cnoreturn.o

echo "==> a struct receiver passed by its ordered registers (orderedreceiver.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name OrderedReceiver orderedreceiver.swift -o libOrderedReceiver.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name OrderedReceiver orderedreceiver.swift -o libOrderedReceiver.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name OrderedReceiver orderedreceiver.swift -o libOrderedReceiver.size.dylib

echo "==> a struct formal with a Float16 field, by its ordered registers (halffield.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name HalfField halffield.swift -o libHalfField.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name HalfField halffield.swift -o libHalfField.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name HalfField halffield.swift -o libHalfField.size.dylib

echo "==> a partial-apply forwarder reading its closure context (closurecontext.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClosureContext closurecontext.swift -o libClosureContext.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClosureContext closurecontext.swift -o libClosureContext.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClosureContext closurecontext.swift -o libClosureContext.size.dylib

echo "==> rethrows with no hook, proven by the error edge of the test (erroredge.s, hand-written)"
$CLANG -arch arm64 -dynamiclib erroredge.s -o libErrorEdge.dylib

echo "==> class methods dispatching through the metadata in x20 (classmetatype.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClassMetatype classmetatype.swift -o libClassMetatype.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassMetatype classmetatype.swift -o libClassMetatype.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClassMetatype classmetatype.swift -o libClassMetatype.size.dylib

echo "==> Unicode.Scalar as one 32-bit integer formal (unicodescalar.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ScalarPiece unicodescalar.swift -o libScalarPiece.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ScalarPiece unicodescalar.swift -o libScalarPiece.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ScalarPiece unicodescalar.swift -o libScalarPiece.size.dylib

echo "==> a suspension-free async function's scalar return (asyncreturn.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name AsyncReturn asyncreturn.swift -o libAsyncReturn.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncReturn asyncreturn.swift -o libAsyncReturn.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name AsyncReturn asyncreturn.swift -o libAsyncReturn.size.dylib

echo "==> a threaded interpreter whose handlers change registers before a computed goto (setbeforejump.c, -O2)"
xcrun clang -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup setbeforejump.c -o libSetBeforeJump.dylib
echo "==> loops that carry their counter and accumulator in the frame (loopframe.c, -O0)"
xcrun clang -arch arm64 -O0 -dynamiclib -undefined dynamic_lookup loopframe.c -o libLoopFrame.O0.dylib
echo "==> C entry points that branch to their Swift functions, one returning a value and one not (cdecltail.swift, -Osize)"
$SWIFTC -parse-as-library -Osize -emit-library -module-name CDeclTail cdecltail.swift -o libCDeclTail.dylib
echo "==> two functions merged into a body that takes type metadata as its extra argument (mergedmeta.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MergedMeta mergedmeta.swift -o libMergedMeta.dylib
echo "==> the same unoptimized: the sum waits in a stack word across the overflow check and is stored through a reloaded copy of x22 (asyncsum.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name AsyncSum asyncsum.swift -o libAsyncSum.none.dylib
echo "==> a running total kept in the async frame across an await (asyncsum.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncSum asyncsum.swift -o libAsyncSum.opt.dylib
echo "==> the same at -Osize: the await goes through outlined fragments and the funclet chain is not recovered (asyncsum.swift, -Osize)"
$SWIFTC -parse-as-library -Osize -emit-library -module-name AsyncSum asyncsum.swift -o libAsyncSum.size.dylib

echo "==> a parameter carried across the entry hop to the generic executor (asyncplain.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncPlain asyncplain.swift -o libAsyncPlain.opt.dylib

echo "==> a parameter carried across a funclet that saves x22 in its frame record (asyncga.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncGA asyncga.swift -o libAsyncGA.opt.dylib

echo "==> an async rethrow and the success return through one exit (asyncthrow.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncThrow asyncthrow.swift -o libAsyncThrow.opt.dylib
echo "==> a generic value bound to AnyObject is a reference in a register (classarchetype.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClassArchetype classarchetype.swift -o libClassArchetype.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassArchetype classarchetype.swift -o libClassArchetype.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClassArchetype classarchetype.swift -o libClassArchetype.size.dylib
echo "==> narrow stack arguments packed to their own alignment (packedstackargs.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name PackedStackArgs packedstackargs.swift -o libPackedStackArgs.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name PackedStackArgs packedstackargs.swift -o libPackedStackArgs.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name PackedStackArgs packedstackargs.swift -o libPackedStackArgs.size.dylib
echo "==> a typed error stored through its buffer beside an indirect result, with authored controls (typederrorbuffer.swift + typederrorbuffer.s, -Onone, -O and -Osize)"
$CLANG -arch arm64 -c typederrorbuffer.s -o typederrorbuffer.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name TypedErrorBuffer typederrorbuffer.swift typederrorbuffer.o -o libTypedErrorBuffer.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TypedErrorBuffer typederrorbuffer.swift typederrorbuffer.o -o libTypedErrorBuffer.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name TypedErrorBuffer typederrorbuffer.swift typederrorbuffer.o -o libTypedErrorBuffer.size.dylib
rm -f typederrorbuffer.o
echo "==> a generic function's witness table past the general registers (witnessstack.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name WitnessStack witnessstack.swift -o libWitnessStack.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name WitnessStack witnessstack.swift -o libWitnessStack.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name WitnessStack witnessstack.swift -o libWitnessStack.size.dylib
echo "==> one register bank full while the other still fills (bankspill.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name BankSpill bankspill.swift -o libBankSpill.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name BankSpill bankspill.swift -o libBankSpill.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name BankSpill bankspill.swift -o libBankSpill.size.dylib
echo "==> a call's result stored to memory (storedresult.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name StoredResult storedresult.swift -o libStoredResult.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name StoredResult storedresult.swift -o libStoredResult.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name StoredResult storedresult.swift -o libStoredResult.size.dylib
echo "==> an awaited two-word struct, one field per register (awaitedpair.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name AwaitedPair awaitedpair.swift -o libAwaitedPair.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitedPair awaitedpair.swift -o libAwaitedPair.opt.dylib
echo "==> a dispatch thunk's receiver in x20, set before an earlier call (thunkreceiver.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ThunkReceiver thunkreceiver.swift -o libThunkReceiver.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ThunkReceiver thunkreceiver.swift -o libThunkReceiver.opt.dylib
echo "==> generic tuple results with one or two leading buffers (tuplebuffer.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name TupleBuffer tuplebuffer.swift -o libTupleBuffer.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TupleBuffer tuplebuffer.swift -o libTupleBuffer.opt.dylib
echo "==> a String split between x7 and the stack, and the formals after it (splitstring.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name SplitString splitstring.swift -o libSplitString.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name SplitString splitstring.swift -o libSplitString.opt.dylib
echo "==> a noncopyable struct's deinit beside a class's destroying destructor (valuedeinit.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ValueDeinit valuedeinit.swift -o libValueDeinit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ValueDeinit valuedeinit.swift -o libValueDeinit.opt.dylib
echo "==> clones that drop an unused formal, and where the others land (deadformal.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name DeadFormal deadformal.swift -o libDeadFormal.dylib
echo "==> a tuple formal, one register per element (tupleformal.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name TupleFormal tupleformal.swift -o libTupleFormal.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TupleFormal tupleformal.swift -o libTupleFormal.opt.dylib
echo "==> integer formals after a native wide integer (wideinteger.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name WideInteger wideinteger.swift -o libWideInteger.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name WideInteger wideinteger.swift -o libWideInteger.opt.dylib
echo "==> an awaited struct of an integer and a Double, x0 and d0 (awaitedmixed.swift, -Onone and -O)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name AwaitedMixed awaitedmixed.swift -o libAwaitedMixed.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitedMixed awaitedmixed.swift -o libAwaitedMixed.opt.dylib
echo "==> an awaited result passed by address (awaitedindirectbuffer.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name AwaitedIndirectBuffer awaitedindirectbuffer.swift -o libAwaitedIndirectBuffer.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitedIndirectBuffer awaitedindirectbuffer.swift -o libAwaitedIndirectBuffer.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name AwaitedIndirectBuffer awaitedindirectbuffer.swift -o libAwaitedIndirectBuffer.size.dylib
echo "==> a generic result sized by the metadata its caller passes, with an authored caller (genericresult.swift + genericresult.s, -Onone)"
$CLANG -arch arm64 -c genericresult.s -o genericresult.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name GenericResult genericresult.swift genericresult.o -o libGenericResult.dylib
rm -f genericresult.o
echo "==> a word-sized integer formal on the stack, with authored frame-word controls (stackscalar.swift + stackscalar.s, -Onone, -O and -Osize)"
$CLANG -arch arm64 -c stackscalar.s -o stackscalar.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name StackScalar stackscalar.swift stackscalar.o -o libStackScalar.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name StackScalar stackscalar.swift stackscalar.o -o libStackScalar.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name StackScalar stackscalar.swift stackscalar.o -o libStackScalar.size.dylib
rm -f stackscalar.o
echo "==> a typed throw handed on through two selects on the flag, with authored controls (typedselectforward.swift + typedselectforward.s, -Onone, -O, -Osize, and -O with library evolution)"
$CLANG -arch arm64 -c typedselectforward.s -o typedselectforward.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name TypedSelectForward typedselectforward.swift typedselectforward.o -o libTypedSelectForward.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TypedSelectForward typedselectforward.swift typedselectforward.o -o libTypedSelectForward.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name TypedSelectForward typedselectforward.swift typedselectforward.o -o libTypedSelectForward.size.dylib
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -module-name TypedSelectForward typedselectforward.swift typedselectforward.o -o libTypedSelectForward.evolution.dylib
rm -f typedselectforward.o
echo "==> a typed throw that joins the return's tail, with two authored bodies (typedthrowtail.swift + typedthrowtail.s, -Onone, -O and -Osize)"
$CLANG -arch arm64 -c typedthrowtail.s -o typedthrowtail.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name TypedThrowTail typedthrowtail.swift typedthrowtail.o -o libTypedThrowTail.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TypedThrowTail typedthrowtail.swift typedthrowtail.o -o libTypedThrowTail.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name TypedThrowTail typedthrowtail.swift typedthrowtail.o -o libTypedThrowTail.size.dylib
rm -f typedthrowtail.o
echo "==> the metadata a generic struct's method receives for its own type (genericself.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name GenericSelf genericself.swift -o libGenericSelf.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name GenericSelf genericself.swift -o libGenericSelf.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name GenericSelf genericself.swift -o libGenericSelf.size.dylib
echo "==> a struct result that is one scalar field, with and without reflection metadata (onefieldresult.swift, -Onone, -O, -Osize, and -O without reflection)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name OneFieldResult onefieldresult.swift -o libOneFieldResult.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name OneFieldResult onefieldresult.swift -o libOneFieldResult.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name OneFieldResult onefieldresult.swift -o libOneFieldResult.size.dylib
$SWIFTC -parse-as-library -O -disable-reflection-metadata -emit-library -module-name OneFieldResult onefieldresult.swift -o libOneFieldResult.noreflection.dylib
echo "==> a class's destroying and deallocating destructor entries (destroyingdeinit.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name DestroyingDeinit destroyingdeinit.swift -o libDestroyingDeinit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name DestroyingDeinit destroyingdeinit.swift -o libDestroyingDeinit.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name DestroyingDeinit destroyingdeinit.swift -o libDestroyingDeinit.size.dylib
echo "==> an async body that proves its leading isolation words, and its @concurrent twin (nonsendingprefix.swift, -Onone, -O and -Osize)"
NONSENDING_PREFIX_TMP=$(mktemp -d)
sed 's/nonisolated(nonsending)/@concurrent/' nonsendingprefix.swift > "$NONSENDING_PREFIX_TMP/nonsendingprefix.swift"
$SWIFTC -parse-as-library -Onone -emit-library -module-name NonsendingPrefix nonsendingprefix.swift -o libNonsendingPrefix.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name NonsendingPrefix nonsendingprefix.swift -o libNonsendingPrefix.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name NonsendingPrefix nonsendingprefix.swift -o libNonsendingPrefix.size.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name NonsendingPrefix "$NONSENDING_PREFIX_TMP/nonsendingprefix.swift" -o libNonsendingPrefix.concurrent.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name NonsendingPrefix "$NONSENDING_PREFIX_TMP/nonsendingprefix.swift" -o libNonsendingPrefix.concurrent.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name NonsendingPrefix "$NONSENDING_PREFIX_TMP/nonsendingprefix.swift" -o libNonsendingPrefix.concurrent.size.dylib
rm -rf "$NONSENDING_PREFIX_TMP"

echo "==> a five-word struct receiver read and changed through its address (indirectself.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name IndirectSelf indirectself.swift -o libIndirectSelf.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name IndirectSelf indirectself.swift -o libIndirectSelf.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name IndirectSelf indirectself.swift -o libIndirectSelf.size.dylib

echo "==> Unmanaged as one reference word (unmanagedpiece.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name UnmanagedPiece unmanagedpiece.swift -o libUnmanagedPiece.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name UnmanagedPiece unmanagedpiece.swift -o libUnmanagedPiece.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name UnmanagedPiece unmanagedpiece.swift -o libUnmanagedPiece.size.dylib

echo "==> a typed pointer field, and a pointer's metatype (pointerfield.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name PointerField pointerfield.swift -o libPointerField.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name PointerField pointerfield.swift -o libPointerField.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name PointerField pointerfield.swift -o libPointerField.size.dylib

echo "==> closures the optimizer merged, with their appended constants (mergedclosure.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name MergedClosure mergedclosure.swift -o libMergedClosure.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name MergedClosure mergedclosure.swift -o libMergedClosure.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name MergedClosure mergedclosure.swift -o libMergedClosure.size.dylib

echo "==> the error a throwing call left, in its catch (callerror.swift against callerrorkit.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name CallErrorKit callerrorkit.swift -o libCallErrorKit.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name CallError -I . -L . -lCallErrorKit callerror.swift -o libCallError.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CallError -I . -L . -lCallErrorKit callerror.swift -o libCallError.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name CallError -I . -L . -lCallErrorKit callerror.swift -o libCallError.size.dylib

echo "==> a class's initializing entry beside its allocating one, and a nested type's (classinit.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClassInit classinit.swift -o libClassInit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassInit classinit.swift -o libClassInit.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClassInit classinit.swift -o libClassInit.size.dylib

echo "==> a struct that wraps a one-field struct, as a formal and a receiver (nestedfield.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name NestedField nestedfield.swift -o libNestedField.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name NestedField nestedfield.swift -o libNestedField.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name NestedField nestedfield.swift -o libNestedField.size.dylib

echo "==> narrow results of a byte swap and a shift by a register (narrowops.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name NarrowOps narrowops.swift -o libNarrowOps.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name NarrowOps narrowops.swift -o libNarrowOps.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name NarrowOps narrowops.swift -o libNarrowOps.size.dylib

echo "==> a generic function's witness calls with no method descriptors (witnessshape.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name WitnessShape witnessshape.swift -o libWitnessShape.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name WitnessShape witnessshape.swift -o libWitnessShape.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name WitnessShape witnessshape.swift -o libWitnessShape.size.dylib

echo "==> the metatype an allocating initializer is entered with (requiredinit.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name RequiredInit requiredinit.swift -o libRequiredInit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name RequiredInit requiredinit.swift -o libRequiredInit.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name RequiredInit requiredinit.swift -o libRequiredInit.size.dylib

echo "==> more integer formals than argument registers (ninthformal.swift, -Onone and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name NinthFormal ninthformal.swift -o libNinthFormal.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name NinthFormal ninthformal.swift -o libNinthFormal.size.dylib

echo "==> an empty struct as a formal, with and without reflection metadata (emptystruct.swift, -Onone, -O, -Osize, and -Onone without reflection)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name EmptyStruct emptystruct.swift -o libEmptyStruct.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name EmptyStruct emptystruct.swift -o libEmptyStruct.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name EmptyStruct emptystruct.swift -o libEmptyStruct.size.dylib
$SWIFTC -parse-as-library -Onone -disable-reflection-metadata -emit-library -module-name EmptyStruct emptystruct.swift -o libEmptyStruct.noreflection.dylib

echo "==> a method specialized to drop its dead self (deadself.swift, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -module-name DeadSelf deadself.swift -o libDeadSelf.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name DeadSelf deadself.swift -o libDeadSelf.size.dylib

echo "==> a one-case enum between other parameters (singletonslot.swift, -Onone, -Osize, and -Onone with library evolution)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name SingletonSlot singletonslot.swift -o libSingletonSlot.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name SingletonSlot singletonslot.swift -o libSingletonSlot.size.dylib
$SWIFTC -parse-as-library -Onone -enable-library-evolution -emit-library -module-name SingletonSlot singletonslot.swift -o libSingletonSlot.resilient.dylib

echo "==> authenticated import stubs and the signed slots they load (authstub.m, arm64e -O2, in both pointer formats)"
$CLANG -arch arm64e -O2 -fno-objc-arc -dynamiclib authstub.m -framework Foundation -o libAuthStub.arm64e.dylib
# An older deployment target keeps the first arm64e pointer format, whose
# binds carry a 16-bit ordinal where the current one carries 24.
$CLANG -arch arm64e -O2 -fno-objc-arc -mmacosx-version-min=11.0 -dynamiclib authstub.m -framework Foundation -o libAuthStub.arm64e.macos11.dylib

echo "==> where each member takes self, found by running it (receiverkit.swift plain and resilient, receivernative.c, receiveruse.swift at -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name ReceiverKit receiverkit.swift \
    -Xlinker -install_name -Xlinker @rpath/libReceiverKit.dylib -o libReceiverKit.dylib
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -emit-module -module-name ReceiverKitResilient receiverkit.swift \
    -Xlinker -install_name -Xlinker @rpath/libReceiverKitResilient.dylib -o libReceiverKitResilient.dylib
for RECEIVER_LEVEL in Onone O Osize; do
    case "$RECEIVER_LEVEL" in
        Onone) RECEIVER_SUFFIX="" ;;
        O) RECEIVER_SUFFIX=".opt" ;;
        Osize) RECEIVER_SUFFIX=".size" ;;
    esac
    $SWIFTC -parse-as-library -$RECEIVER_LEVEL -emit-library -module-name ReceiverUse receiveruse.swift \
        -I . -L . -lReceiverKit -Xlinker -rpath -Xlinker @loader_path -o libReceiverUse$RECEIVER_SUFFIX.dylib
    $SWIFTC -parse-as-library -$RECEIVER_LEVEL -D RESILIENT -emit-library -module-name ReceiverUseResilient receiveruse.swift \
        -I . -L . -lReceiverKitResilient -Xlinker -rpath -Xlinker @loader_path -o libReceiverUseResilient$RECEIVER_SUFFIX.dylib
done
$CLANG -O1 receivernative.c -o receiver-native-oracle

echo "==> an address kept in x20 across another module's struct member is no receiver (foreignvalueselfkit.swift -O; foreignvalueself.swift + .s, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name ForeignValueSelfKit foreignvalueselfkit.swift \
    -Xlinker -install_name -Xlinker @rpath/libForeignValueSelfKit.dylib -o libForeignValueSelfKit.dylib
FOREIGN_VALUE_SELF_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c foreignvalueself.s -o "$FOREIGN_VALUE_SELF_TMP/entry.o"
for FOREIGN_VALUE_SELF_LEVEL in Onone O Osize; do
    case "$FOREIGN_VALUE_SELF_LEVEL" in
        Onone) FOREIGN_VALUE_SELF_SUFFIX="" ;;
        O) FOREIGN_VALUE_SELF_SUFFIX=".opt" ;;
        Osize) FOREIGN_VALUE_SELF_SUFFIX=".size" ;;
    esac
    $SWIFTC -parse-as-library -$FOREIGN_VALUE_SELF_LEVEL -emit-library -module-name ForeignValueSelf \
        foreignvalueself.swift "$FOREIGN_VALUE_SELF_TMP/entry.o" -I . -L . -lForeignValueSelfKit \
        -Xlinker -rpath -Xlinker @loader_path -o libForeignValueSelf$FOREIGN_VALUE_SELF_SUFFIX.dylib
done
rm -rf "$FOREIGN_VALUE_SELF_TMP"

echo "==> a producer whose result is retained in the tail (tailretain.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name TailRetain tailretain.swift -o libTailRetain.dylib

echo "==> bodies with no recovered statement, for three different reasons (emptycauses.swift + emptycauses.c, -O)"
$CLANG -O2 -c emptycauses.c -o emptycauses.o
$SWIFTC -parse-as-library -O -emit-library -module-name EmptyCauses emptycauses.swift emptycauses.o -o libEmptyCauses.dylib
rm -f emptycauses.o

echo "==> an Int captured by value and by address through a closure specialization (capturecategory.swift, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -module-name CaptureCategory capturecategory.swift -o libCaptureCategory.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name CaptureCategory capturecategory.swift -o libCaptureCategory.osize.dylib

echo "==> a task switch and a runtime wait, bound to the runtime, to in-image twins and to another image's (hoptwin.s)"
$CLANG -dynamiclib -x assembler-with-cpp hoptwin.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswift_Concurrency -o libHopReal.dylib
$CLANG -dynamiclib -DTWIN -x assembler-with-cpp hoptwin.s -o libHopTwin.dylib
$CLANG -dynamiclib -DPROVIDER -x assembler-with-cpp hoptwin.s -install_name @rpath/libHopProvider.dylib -o libHopProvider.dylib
$CLANG -dynamiclib -x assembler-with-cpp hoptwin.s -L. -lHopProvider -o libHopForeign.dylib

echo "==> the emulator oracle: any address, any register, traps and loops as outcomes (emuoracle.c, needs Unicorn)"
if pkg-config --exists unicorn 2>/dev/null; then
    $CLANG -O1 $(pkg-config --cflags --libs unicorn) emuoracle.c -o emu-oracle
else
    echo "    skipped: Unicorn is not installed (brew install unicorn); the enforcing suite names emu-oracle as missing"
fi

echo "==> throws(Never) specializations serialized by an -O library and emitted by an -Onone client (typedthrowsnever_lib.swift -O, typedthrowsnever.swift -Onone)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name TypedThrowsNeverLib typedthrowsnever_lib.swift -o libTypedThrowsNeverLib.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name TypedThrowsNever typedthrowsnever.swift -I . -L . -lTypedThrowsNeverLib -o libTypedThrowsNever.dylib

echo "==> a context slot escaping through a reloaded context pointer (staleslot.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StaleSlot staleslot.swift -o libStaleSlot.opt.dylib

echo "==> C callees without signatures (callreads.c, -O0 and -O1)"
for level in O0 O1; do
    xcrun clang -arch arm64 -$level -dynamiclib callreads.c -o libCallReads.$level.dylib
done

echo "==> codegen fixture (-O), plus a stripped copy — compiler idioms in an image of their own"
$SWIFTC -parse-as-library -O -emit-library -module-name Codegen codegen.swift -o libCodegen.opt.dylib
cp libCodegen.opt.dylib libCodegen.opt.stripped.dylib
strip -x libCodegen.opt.stripped.dylib 2>/dev/null || strip libCodegen.opt.stripped.dylib

echo "==> call-arity fixture (-Onone and -O) — arguments laid out from the callee's signature"
$SWIFTC -parse-as-library -Onone -emit-library -module-name CallArity callarity.swift -o libCallArity.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CallArity callarity.swift -o libCallArity.opt.dylib

echo "==> String and inout parameter footprints (stringarity.swift, -O): two registers for a String, one for inout"
$SWIFTC -parse-as-library -O -emit-library -module-name StringArity stringarity.swift -o libStringArity.dylib

echo "==> Optional scalar parameter footprints (optionalscalars.swift, -O): a payload and a tag byte"
$SWIFTC -parse-as-library -O -emit-library -module-name OptionalScalars optionalscalars.swift -o libOptionalScalars.dylib

echo "==> calls that take fewer arguments than the live registers: a metadata accessor and swift_getObjectType from @objc initializers (runtimearity.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name RuntimeArity runtimearity.swift -o libRuntimeArity.dylib

echo "==> stores that fill part of a field, or a two-word field with one stp or one q register (fieldwrites.swift, -O; objc_field_copy.m, -O2)"
$SWIFTC -parse-as-library -O -emit-library -module-name FieldWrites fieldwrites.swift -o libFieldWrites.dylib
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation objc_field_copy.m -o libObjCFieldCopy.dylib
$CLANG -fobjc-arc -O0 -dynamiclib -framework Foundation objc_field_copy.m -o libObjCFieldCopy.O0.dylib

echo "==> an ARC factory that configures the object it returns through a tail objc_autoreleaseReturnValue (objc_factory_return.m, -O2 and -O0)"
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation objc_factory_return.m -o libObjCFactoryReturn.dylib
$CLANG -fobjc-arc -O0 -dynamiclib -framework Foundation objc_factory_return.m -o libObjCFactoryReturn.O0.dylib

echo "==> ordinary super results and receiver adoption inside ObjC initializers (objc_super_initializer.m, -O0/-O2/-Os)"
$CLANG -fobjc-arc -O0 -dynamiclib -framework Foundation objc_super_initializer.m -o libObjCSuperInitializer.O0.dylib
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation objc_super_initializer.m -o libObjCSuperInitializer.dylib
$CLANG -fobjc-arc -Os -dynamiclib -framework Foundation objc_super_initializer.m -o libObjCSuperInitializer.Os.dylib

echo "==> paired stores covering two ivars, aligned or not with them (objc_pair_stores.m, -O2)"
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation objc_pair_stores.m -o libObjCPairStores.dylib

echo "==> a struct-returning send's lanes passed on to a C call (objc_struct_lanes.m, -O2)"
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation -framework CoreGraphics -framework OpenGL objc_struct_lanes.m -o libObjCStructLanes.dylib

echo "==> float constants inside float expressions (float_constants.c, -O2)"
$CLANG -O2 -dynamiclib -framework OpenGL -framework CoreFoundation float_constants.c -o libFloatConstants.dylib

echo "==> LSE and RCpc atomics on a plain arm64 slice (atomics.c, -O2)"
$CLANG -O2 -dynamiclib atomics.c -o libAtomics.dylib

echo "==> calls of SDK C functions laid out from their declarations (c_prototypes.c, -O2)"
$CLANG -O2 -dynamiclib -framework CoreGraphics -framework OpenGL -undefined dynamic_lookup c_prototypes.c -o libCPrototypes.dylib
echo "==> unbound SDK spellings must not donate C prototypes (c_prototypes.c, -O2, dynamic lookup)"
$CLANG -O2 -dynamiclib -framework OpenGL -undefined dynamic_lookup c_prototypes.c -o libCPrototypes.unbound.dylib

echo "==> a Swift @objc getter thunk returning an untracked ivar (objc_thunk_return.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ObjCThunkReturn objc_thunk_return.swift -o libObjCThunkReturn.dylib

echo "==> an autoreleased object used twice, without ARC (objc_autorelease.m, -O2)"
$CLANG -fno-objc-arc -O2 -dynamiclib -framework Foundation objc_autorelease.m -o libObjCAutorelease.dylib

echo "==> a call whose result only an argument an untyped send drops holds (objc_dropped_result.m, -O2)"
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation objc_dropped_result.m -o libObjCDroppedResult.dylib

echo "==> a field of self held in a register across a call that writes it (field_aliases.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name FieldAliases field_aliases.swift -o libFieldAliases.dylib

echo "==> calls to generic specializations, laid out from their substitutions (specializations.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name Specializations specializations.swift -o libSpecializations.dylib

echo "==> a dropped metatype after a resilient typed-error SIL result (resilienttypederror*.swift, -O/-Osize, macOS 15)"
resilient_spec_sdk="$(xcrun --sdk macosx --show-sdk-path)"
$SWIFTC -sdk "$resilient_spec_sdk" -target arm64-apple-macosx15.0 -parse-as-library -O -enable-library-evolution -emit-module -emit-library -module-name RemoteErrors resilienttypederror_errors.swift -emit-module-path RemoteErrors.swiftmodule -Xlinker -install_name -Xlinker @rpath/libRemoteErrors.dylib -o libRemoteErrors.dylib
$SWIFTC -sdk "$resilient_spec_sdk" -target arm64-apple-macosx15.0 -parse-as-library -O -emit-library -module-name RemoteClient resilienttypederror.swift -I . -L . -lRemoteErrors -Xlinker -rpath -Xlinker @loader_path -o libResilientTypedError.dylib
$SWIFTC -sdk "$resilient_spec_sdk" -target arm64-apple-macosx15.0 -parse-as-library -Osize -emit-library -module-name RemoteClient resilienttypederror.swift -I . -L . -lRemoteErrors -Xlinker -rpath -Xlinker @loader_path -o libResilientTypedError.Osize.dylib

echo "==> inactive register in an indirect typed throw (TypedErrorProbe, all levels)"
(
    typed_error_tmp=$(mktemp -d)
    trap 'rm -rf -- "$typed_error_tmp"' EXIT
    typed_error_sdk=$(xcrun --sdk macosx --show-sdk-path)
    for level in Onone O Osize; do
        module_dir="$typed_error_tmp/$level"
        mkdir "$module_dir"
        # Build one provider object per optimization mode for both link products.
        swift_args=(-sdk "$typed_error_sdk" -target arm64-apple-macosx15.0
                    -swift-version 6 -parse-as-library "-$level")
        $SWIFTC "${swift_args[@]}" -module-name TypedErrorProbe -whole-module-optimization \
            -emit-module -emit-module-path "$module_dir/TypedErrorProbe.swiftmodule" \
            typed_error_inactive_provider.swift typed_error_four_words.swift
        $SWIFTC "${swift_args[@]}" -module-name TypedErrorProbe -whole-module-optimization \
            -emit-object typed_error_inactive_provider.swift typed_error_four_words.swift \
            -o "$module_dir/provider.o"
        for tag in 0 1; do
            $CLANG -target arm64-apple-macosx15.0 -isysroot "$typed_error_sdk" \
                "-DINACTIVE_X0=$tag" -c typed_error_inactive_veneer.S -o "$module_dir/veneer.o"
            $SWIFTC "${swift_args[@]}" -emit-library "$module_dir/provider.o" "$module_dir/veneer.o" \
                -Xlinker -install_name -Xlinker @rpath/libTypedErrorProbe.dylib \
                -o "libTypedErrorInactive$tag.$level.dylib"
        done
        # Use one client for both variants. The test stages each library under
        # its common install name next to a copy of that same executable.
        $SWIFTC "${swift_args[@]}" -module-name WrappedClientV2 -I "$module_dir" \
            -L "$PWD" "-lTypedErrorInactive0.$level" typed_error_inactive_client.swift \
            -Xlinker -rpath -Xlinker @executable_path -o "typed-error-inactive-$level-oracle"
    done
)

echo "==> conditions comparing against a literal holding a quote (quoted_conditions.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name QuotedConditions quoted_conditions.swift -o libQuotedConditions.dylib

echo "==> literals holding a quote, a backslash or a scalar a reader cannot see (literal_escapes.swift, -O and -Onone; literal_escapes.m, -O2)"
$SWIFTC -parse-as-library -O -emit-library -module-name LiteralEscapes literal_escapes.swift -o libLiteralEscapes.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name LiteralEscapes literal_escapes.swift -o libLiteralEscapes.Onone.dylib
$CLANG -fobjc-arc -O2 -dynamiclib -framework Foundation literal_escapes.m -o libObjCLiteralEscapes.dylib

echo "==> an in-image function named like a libc entry of known arity (arity_twin.c, -O2)"
$CLANG -O2 -dynamiclib arity_twin.c -o libArityTwin.dylib

echo "==> in-image functions named like C library functions, with other bodies (libc_twins.c, -O2 -fno-builtin)"
$CLANG -O2 -fno-builtin -dynamiclib libc_twins.c -o libLibcTwins.dylib

echo "==> a class field of an imported C struct, read through its member (cstructfield.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name CStructField cstructfield.swift -o libCStructField.dylib

echo "==> a field tested after it was overwritten (fieldstore.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name FieldStore fieldstore.swift -o libFieldStore.dylib

echo "==> an inner loop's exit that leaves the outer loop too (loopexit.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name LoopExit loopexit.swift -o libLoopExit.dylib

echo "==> the same ObjC with opcode rebases and with chained fixups (opcodefixups.m, -O1)"
$CLANG -fobjc-arc -O1 -dynamiclib -framework Foundation -mmacosx-version-min=11.0 opcodefixups.m -o libOpcodeFixups.dylib
$CLANG -fobjc-arc -O1 -dynamiclib -framework Foundation -mmacosx-version-min=13.0 opcodefixups.m -o libOpcodeFixups.chained.dylib

echo "==> SDK sends returning an NSRange in x0 and x1 (objc_range_return.m, -O1)"
$CLANG -fobjc-arc -O1 -dynamiclib -framework Foundation -framework AppKit objc_range_return.m -o libObjCRangeReturn.dylib

echo "==> variadic SDK selectors outside the name suffixes (objc_variadic_selectors.m, -O1)"
$CLANG -fobjc-arc -O1 -dynamiclib -framework Foundation objc_variadic_selectors.m -o libObjCVariadicSelectors.dylib

echo "==> direct calls in a stripped executable with no function starts (mergedcalls.c, -O1)"
$CLANG -O1 mergedcalls.c -Wl,-no_function_starts -o mergedcalls.stripped
xcrun strip mergedcalls.stripped

echo "==> a receiver left in x20 across a call to another module (selfagain.swift, selfagainkit.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name SelfAgainKit selfagainkit.swift -o libSelfAgainKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name SelfAgain selfagain.swift -I . -L . -lSelfAgainKit -o libSelfAgain.dylib

echo "==> a protocol witness that tail-calls its member (witnesstail.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name WitnessTail witnesstail.swift -o libWitnessTail.dylib

echo "==> a closure's captures passed after its formals (closurecapture.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClosureCapture closurecapture.swift -o libClosureCapture.dylib

echo "==> a small struct's self words after its formals (valueselfwords.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ValueSelfWords valueselfwords.swift -o libValueSelfWords.dylib

echo "==> the platform register across a call (platformregister.s)"
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup platformregister.s -o libPlatformRegister.dylib

echo "==> direct Objective-C methods nothing calls, beside late-installed IMPs (objcdirectentry.m, -O0 and -O1)"
$CLANG -O0 -fobjc-arc -dynamiclib -framework Foundation objcdirectentry.m -o libObjCDirectEntry.O0.dylib
$CLANG -O1 -fobjc-arc -dynamiclib -framework Foundation objcdirectentry.m -o libObjCDirectEntry.O1.dylib
echo "==> a message that returns two doubles in d0 and d1 (objchfaresult.m, -O0 and -O1)"
$CLANG -O0 -fobjc-arc -dynamiclib -framework Foundation objchfaresult.m -o libObjCHFAResult.O0.dylib
$CLANG -O1 -fobjc-arc -dynamiclib -framework Foundation objchfaresult.m -o libObjCHFAResult.O1.dylib

echo "==> an HFA that does not fit the v registers left spills whole, and the double after it too (objchfaspill.m, -O1/-O2)"
for opt in O1 O2; do
  $CLANG -$opt -fobjc-arc -dynamiclib -framework Foundation objchfaspill.m -o libObjCHFASpill.$opt.dylib
done
echo "==> a message that returns two integer words in x0 and x1 (objcpairresult.m, -O0 and -O1)"
$CLANG -O0 -fobjc-arc -dynamiclib -framework Foundation objcpairresult.m -o libObjCPairResult.O0.dylib
$CLANG -O1 -fobjc-arc -dynamiclib -framework Foundation objcpairresult.m -o libObjCPairResult.O1.dylib

echo "==> a two-word message result handed on, stored, or dropped before another send (objcpairforward.m, -O0, -O1 and -Os)"
$CLANG -O0 -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation objcpairforward.m -o libObjCPairForward.O0.dylib
$CLANG -O1 -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation objcpairforward.m -o libObjCPairForward.O1.dylib
$CLANG -Os -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation objcpairforward.m -o libObjCPairForward.Os.dylib
echo "==> a two-long struct passed by value to a typed send, and the shapes that stay declined (objcpairargument.m, -O0, -O1 and -Os, and with a clashing category)"
for level in O0 O1 Os; do
  $CLANG -arch arm64 -$level -fobjc-arc -dynamiclib -framework Foundation objcpairargument.m -o libObjCPairArgument.$level.dylib
  $CLANG -arch arm64 -$level -fobjc-arc -dynamiclib -framework Foundation -DF05C_CLASH objcpairargument.m -o libObjCPairArgumentClash.$level.dylib
done
echo "==> a nil message's indirect result, with authored byte coverage controls (objcnilbuffer.m and .s, -O0, -O and -Os)"
$CLANG -arch arm64 -O0 -fobjc-arc -dynamiclib -framework Foundation objcnilbuffer.m objcnilbuffer.s -o libObjCNilBuffer.O0.dylib
$CLANG -arch arm64 -O -fobjc-arc -dynamiclib -framework Foundation objcnilbuffer.m objcnilbuffer.s -o libObjCNilBuffer.O.dylib
$CLANG -arch arm64 -Os -fobjc-arc -dynamiclib -framework Foundation objcnilbuffer.m objcnilbuffer.s -o libObjCNilBuffer.Os.dylib
echo "==> direct Objective-C methods, no _cmd (objcdirect.m, -O0 and -O1)"
$CLANG -O0 -fobjc-arc -dynamiclib -framework Foundation objcdirect.m -o libObjCDirect.O0.dylib
$CLANG -O1 -fobjc-arc -dynamiclib -framework Foundation objcdirect.m -o libObjCDirect.dylib

echo "==> optional protocol properties, decided by the getter's list (objcoptionalprop.m, -O1)"
$CLANG -O1 -fobjc-arc -dynamiclib -framework Foundation objcoptionalprop.m -o libObjCOptionalProp.dylib

echo "==> a frame slot set by a store and then grown through its address (stringbuild.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library stringbuild.swift -module-name StringBuild -o libStringBuild.O.dylib

echo "==> a weak reference loaded strongly, stored to a slot and reloaded for a send (weakloadstore.m, -O0)"
$CLANG -fobjc-arc -O0 -dynamiclib -framework Foundation weakloadstore.m -o libWeakLoadStore.O0.dylib

echo "==> a computed goto's exit is reached only through an unproven indirect jump (computedgoto.c, -O0 and -O1)"
$CLANG -O0 -dynamiclib computedgoto.c -o libComputedGoto.O0.dylib
$CLANG -O1 -dynamiclib computedgoto.c -o libComputedGoto.O1.dylib

echo "==> a default argument's generator takes no parameters (defaultargument.swift, -Onone)"
xcrun swiftc -Onone -parse-as-library -emit-library defaultargument.swift -module-name DefaultArgument -o libDefaultArgument.dylib

echo "==> calls through a register to an in-image function (registercall.s)"
$CLANG -arch arm64 -dynamiclib registercall.s -o libRegisterCall.dylib

echo "==> a chained bind whose 64-bit import addend has the top bit set (bindaddend.s)"
$CLANG -arch arm64 -dynamiclib bindaddend.s -lobjc -o libBindAddend.dylib

echo "==> throwing getters whose storage type is a function type (throwinggetter.swift, -O)"
$SWIFTC -O -parse-as-library -emit-library -module-name TG throwinggetter.swift -o libThrowingGetter.dylib

echo "==> preconditions that branch to a trap on overflow or carry flags, beside real overflow checks (guardfold.swift, -O)"
$SWIFTC -O -parse-as-library -emit-library -module-name GF guardfold.swift -o libGuardFold.dylib

echo "==> resilient structs and enums are passed by address (resilient.swift, resilient_tail.s, -O -enable-library-evolution)"
$CLANG -arch arm64 -c resilient_tail.s -o resilient_tail.o
$SWIFTC -O -parse-as-library -emit-library -enable-library-evolution -module-name RS resilient.swift resilient_tail.o -o libResilient.dylib
rm -f resilient_tail.o

echo "==> a caller filling a new async context's header, at -Onone word by word (asyncheader.swift, -Onone)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name AH asyncheader.swift -o libAsyncHeader.Onone.dylib

echo "==> throws of an error that already exists: a parameter, a stored property, a caught error (throwvalue.swift, -Onone, -O)"
for level in Onone O; do
    $SWIFTC -$level -parse-as-library -emit-library -module-name TV throwvalue.swift -o libThrowValue.$level.dylib
done

echo "==> how x20 carries self into, across and out of calls, tail calls included (selfregister.s)"
$CLANG -arch arm64 -dynamiclib selfregister.s -o libSelfRegister.dylib

echo "==> local functions and defer bodies take their captures as arguments (localfunction.swift, -Onone)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name LF localfunction.swift -o libLocalFunction.Onone.dylib

echo "==> stores through outlined copy helpers and the existential assign helper (hiddenstore.swift, -Onone, -O)"
for level in Onone O; do
    $SWIFTC -$level -parse-as-library -emit-library -module-name HS hiddenstore.swift -o libHiddenStore.$level.dylib
done

echo "==> when a tail branch to a C-named callee returns its result (tailprototype.swift + tailprototype_twin.c, -O)"
$CLANG -O2 -fno-builtin -c tailprototype_twin.c -o tailprototype_twin.o
xcrun swiftc -O -parse-as-library -emit-library tailprototype.swift tailprototype_twin.o -module-name TailPrototype -Xlinker -undefined -Xlinker dynamic_lookup -o libTailPrototype.dylib
rm -f tailprototype_twin.o

echo "==> objc_opt_new is a +new send (optnew.m, -O2)"
$CLANG -O2 -fobjc-arc -dynamiclib -framework Foundation optnew.m -o libOptNew.dylib

echo "==> runtime calls that are statements, not ARC noise (runtimestatements.m, -O2)"
$CLANG -O2 -fobjc-arc -dynamiclib -framework Foundation -undefined dynamic_lookup runtimestatements.m -o libRuntimeStatements.dylib

echo "==> constant NSStrings by their flags and length: UTF-16, NUL, empty (cfstrings.m, -O2)"
$CLANG -O2 -fobjc-arc -dynamiclib -framework Foundation cfstrings.m -o libCFStrings.dylib
$CLANG -arch arm64 -dynamiclib -framework Foundation cfstrings_short.s -o libCFStringsShort.dylib

echo "==> AnyObject.Type in one register (anyobjectmeta.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library anyobjectmeta.swift -module-name AnyObjectMeta -o libAnyObjectMeta.dylib

echo "==> tail branches to a getter and to runtime entry points (tailforward.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library tailforward.swift -module-name TailForward -o libTailForward.dylib

echo "==> signed orderings on unsigned operands, and UInt against Int (signedcompare.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library signedcompare.swift -module-name SignedCompare -o libSignedCompare.dylib

echo "==> what x0 holds at a C function's return, no signature (unprovenresult.c, -O2)"
$CLANG -O2 -dynamiclib -undefined dynamic_lookup unprovenresult.c -o libUnprovenResult.dylib

echo "==> value self from both register banks (mixedself.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library mixedself.swift -module-name MixedSelf -o libMixedSelf.dylib

echo "==> key path intrinsics with live registers past their arguments (keypathintrinsics.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library keypathintrinsics.swift -module-name KeyPathIntrinsics -o libKeyPathIntrinsics.dylib
echo "==> key path assembly with an explicit Swift runtime provider (keypathintrinsics.s)"
keypath_runtime_sdk=$(xcrun --sdk macosx --show-sdk-path)
$CLANG -arch arm64 -dynamiclib -L "$keypath_runtime_sdk/usr/lib/swift" -lswiftCore keypathintrinsics.s -o libKeyPathIntrinsicsAsm.dylib
echo "==> unbound key path spellings decline the runtime prototype (keypathintrinsics.s, dynamic lookup)"
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup keypathintrinsics.s -o libKeyPathIntrinsicsAsm.unbound.dylib

echo "==> a signed conversion of an unsigned argument (signedfloat.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library signedfloat.swift -module-name SignedFloat -o libSignedFloat.dylib

echo "==> a compare that writes its own operand (writtenflags.c, -O1 and -O2)"
$CLANG -O1 -dynamiclib -undefined dynamic_lookup writtenflags.c -o libWrittenFlags.O1.dylib
$CLANG -O2 -dynamiclib -undefined dynamic_lookup writtenflags.c -o libWrittenFlags.dylib

echo "==> loops whose bodies end in an if/else that leaves on both arms (deadexit.s)"
$CLANG -arch arm64 -dynamiclib deadexit.s -o libDeadExit.dylib

echo "==> a loop counter held in a register (registerloop.swift, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -module-name RegisterLoop registerloop.swift -o libRegisterLoop.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name RegisterLoop registerloop.swift -o libRegisterLoop.Osize.dylib

echo "==> an in-image callee that reads a stack argument, framed or not (stackargs.c, -O1, -O0 and -Oz)"
$CLANG -O1 -dynamiclib -undefined dynamic_lookup stackargs.c -o libStackArgs.dylib
$CLANG -O0 -dynamiclib -undefined dynamic_lookup stackargs.c -o libStackArgs.O0.dylib
$CLANG -Oz -dynamiclib -undefined dynamic_lookup stackargs.c -o libStackArgs.Oz.dylib

echo "==> an in-image C variadic: va_start makes the address of the incoming stack and loads nothing from it (vastartcallee.c, -O0, -O2 and -Os)"
$CLANG -O0 -dynamiclib -undefined dynamic_lookup vastartcallee.c -o libVaStartCallee.O0.dylib
$CLANG -O2 -dynamiclib -undefined dynamic_lookup vastartcallee.c -o libVaStartCallee.O2.dylib
$CLANG -Os -dynamiclib -undefined dynamic_lookup vastartcallee.c -o libVaStartCallee.Os.dylib

echo "==> SDK calls from their declarations: open, fcntl, ioctl, closedir, sysctl (variadic_calls.c, -O1)"
$CLANG -O1 -dynamiclib variadic_calls.c -o libVariadicCalls.dylib

echo "==> a call that only decides a branch whose arms render nothing (consumed_call.c, -O1)"
$CLANG -O1 -dynamiclib -undefined dynamic_lookup consumed_call.c -o libConsumedCall.dylib

echo "==> variadic ObjC fixture (-O1) — format arguments on the stack"
$CLANG -O1 -fobjc-arc -framework Foundation -dynamiclib variadic.m -o libVariadic.dylib

echo "==> vector-register lanes (vectorlane.m -O0/-O2, vectorlane.swift -Onone/-O): a d0 read after movi v0.2d, #0"
$CLANG -arch arm64 -O0 -fobjc-arc -framework Foundation -dynamiclib vectorlane.m -o libVectorLane.O0.dylib
$CLANG -arch arm64 -O2 -fobjc-arc -framework Foundation -dynamiclib vectorlane.m -o libVectorLane.O2.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name VectorLane vectorlane.swift -o libVectorLaneSwift.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name VectorLane vectorlane.swift -o libVectorLaneSwift.O.dylib

echo "==> floating variadic slots (variadicfloat.m, -O0 and -O2): a double passed as its bits"
$CLANG -arch arm64 -O0 -fobjc-arc -framework Foundation -dynamiclib variadicfloat.m -o libVariadicFloat.O0.dylib
$CLANG -arch arm64 -O2 -fobjc-arc -framework Foundation -dynamiclib variadicfloat.m -o libVariadicFloat.O2.dylib

echo "==> jump-table fixture (C, -O1) — compressed byte and halfword tables"
$CLANG -O1 -dynamiclib switches.c -o libSwitches.dylib
# arm64e lowers the same switches to the hardened form (csel clamp, ldrsw entries).
$CLANG -arch arm64e -O1 -dynamiclib switches.c -o libSwitches.arm64e.dylib

echo "==> a switch on a 32-bit subject: the table index is a zero-extended copy of the guarded word (wordswitch.c, -O1, arm64 and arm64e)"
$CLANG -O1 -dynamiclib wordswitch.c -o libWordSwitch.dylib
$CLANG -arch arm64e -O1 -dynamiclib wordswitch.c -o libWordSwitch.arm64e.dylib

echo "==> ABI-source fixtures and native oracles (result and value-self registers)"
./build-abi-source.sh

echo "==> Objective-C outgoing-send fixtures (mixed x/v argument banks)"
./build-outgoing-objc.sh
./build-objc-nonself-outgoing.sh

echo "==> two-module identity fixtures (enum and class named in another module)"
./build-enum-identity.sh
./build-class-identity.sh
./build-field-identity.sh

echo "==> resilient reconstruction fixture (library evolution) — coroutine accessors"
# Library evolution forces opaque accessors, so a public stored property gets a
# synthesized `_modify`/`_read` yield_once coroutine (absent from a fragile build).
$SWIFTC -parse-as-library -Onone -g -enable-library-evolution -emit-library -module-name Reconstruction reconstruction.swift -o libReconstruction.resilient.dylib

echo "==> indirect-result fixture (-Onone -g, and -O) — x8 result buffers"
$SWIFTC -parse-as-library -Onone -g -emit-library -module-name Indirect indirect.swift -o libIndirect.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name Indirect indirect.swift -o libIndirect.opt.dylib

echo "==> conversions fixture (-Onone -g dylib, and -O) — int/float conversions"
$SWIFTC -parse-as-library -Onone -g -emit-library -module-name Conversions conversions.swift -o libConversions.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name Conversions conversions.swift -o libConversions.opt.dylib

echo "==> runtime ivar fixture (-O) — ivar offsets computed at load time"
$SWIFTC -parse-as-library -O -emit-library -module-name RuntimeIvars runtimeivars.swift -o libRuntimeIvars.dylib

echo "==> copy-on-write fixture (-O) — the uniqueness check is a Bool"
$SWIFTC -parse-as-library -O -emit-library -module-name Cow cow.swift -o libCow.dylib

echo "==> same-name classes fixture (-O) — vtable dispatch must not cross classes"
$SWIFTC -parse-as-library -O -emit-library -module-name SameName samename.swift -o libSameName.dylib

echo "==> async inout fixture (-O) — a context slot whose address escapes"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncInout asyncinout.swift -o libAsyncInout.dylib

echo "==> Imported class signatures without class-symbol references"
$SWIFTC -parse-as-library -O -emit-library -module-name ImportedClassProbe importedclasses.swift -o libImportedClassProbe.opt.dylib

echo "==> native scalar research corpus with complement/shift/selection cases (researchinteger.swift, -Onone/-O/-Osize)"
for research_configuration in 'ResearchOnone -Onone' 'ResearchOptimized -O' 'ResearchSize -Osize'; do
    read -r research_module research_optimization <<< "$research_configuration"
    $SWIFTC -parse-as-library "$research_optimization" -emit-library -module-name "$research_module" researchinteger.swift -o "lib${research_module}.dylib"
done

echo "==> loop entry constants and nested resets (loopentry.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name LoopEntry loopentry.swift -o libLoopEntry.dylib

echo "==> compares fixture (-O) — cmn compares with the negated operand"
$SWIFTC -parse-as-library -O -emit-library -module-name Compares compares.swift -o libCompares.dylib

echo "==> swifterror probe (-O, and stripped) — callees with no name to say they throw"
$SWIFTC -parse-as-library -O -emit-library -module-name SwiftErrorProbe swifterror.swift -o libSwiftErrorProbe.dylib
cp libSwiftErrorProbe.dylib libSwiftErrorProbe.stripped.dylib
strip -x libSwiftErrorProbe.stripped.dylib 2>/dev/null || strip libSwiftErrorProbe.stripped.dylib

echo "==> async fixture (-Onone -g dylib) — entry + resume funclets"
$SWIFTC -parse-as-library -Onone -g -emit-library -module-name AsyncFns asyncfns.swift -o libAsyncFns.dylib

echo "==> async fixture (-O), plus a stripped copy — funclets only in LC_FUNCTION_STARTS"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncFns asyncfns.swift -o libAsyncFns.opt.dylib
cp libAsyncFns.opt.dylib libAsyncFns.opt.stripped.dylib
strip -x libAsyncFns.opt.stripped.dylib 2>/dev/null || strip libAsyncFns.opt.stripped.dylib

echo "==> encryptable dylib (-Onone, ld -encryptable): LC_ENCRYPTION_INFO_64, cryptid 0"
$SWIFTC -parse-as-library -emit-library -module-name Encryptable encryptable.swift -o libEncryptable.dylib -Xlinker -encryptable

echo "==> functions in __TEXT,__realtime and __TEXT,__text_cold (codesections.c, -O1)"
xcrun clang -arch arm64 -O1 -dynamiclib codesections.c -o libCodeSections.dylib

echo "==> absolute symbols, one of them -1 (absolutesymbols.s): constants, not addresses"
xcrun clang -arch arm64 -dynamiclib absolutesymbols.s -o libAbsoluteSymbols.dylib

echo "==> a negative symbol offset (negativeabsolute.s): N_ABS with bit 63 set, beside a folded address"
xcrun clang -arch arm64 -dynamiclib negativeabsolute.s -o libNegativeAbsolute.dylib

echo "==> bitfield ivars sharing an offset (objcbitfields.m, -O1): only the bit tells them apart"
xcrun clang -arch arm64 -O1 -dynamiclib -framework Foundation objcbitfields.m -o libObjCBitfields.dylib

echo "==> SVE writes to z registers (sveregisters.s): no scalar model, and z0 aliases v0"
xcrun clang -arch arm64 -march=armv8-a+sve -dynamiclib sveregisters.s -o libSVERegisters.dylib

echo "==> Go program, stripped and not (gofunctions/): functions only in __gopclntab"
if command -v go >/dev/null; then
    (cd gofunctions && GOFLAGS=-mod=mod GOOS=darwin GOARCH=arm64 go build -trimpath -o ../goProgram .)
    (cd gofunctions && GOFLAGS=-mod=mod GOOS=darwin GOARCH=arm64 go build -trimpath -ldflags="-s -w" -o ../goProgram.stripped .)
else
    echo "    go is not installed: goProgram and goProgram.stripped not built"
fi

echo "==> first function's symbol stripped (localfirst.s, strip -x): objdump's path line is no label"
xcrun clang -arch arm64 -dynamiclib localfirst.s -o libLocalFirst.stripped.dylib
strip -x libLocalFirst.stripped.dylib

echo "==> no LC_FUNCTION_STARTS (nofunctionstarts.c, -Wl,-no_function_starts): symbols bound a decode"
xcrun clang -arch arm64 -O1 -dynamiclib nofunctionstarts.c -o libNoFunctionStarts.dylib -Wl,-no_function_starts

echo "==> accessor extents past 6 KB, synthesized and custom (accessorextent*.m, -no_function_starts, strip -x)"
xcrun clang -arch arm64 -O1 -dynamiclib -framework Foundation accessorextent.m -o libAccessorExtent.dylib -Wl,-no_function_starts
strip -x libAccessorExtent.dylib
xcrun clang -arch arm64 -O1 -dynamiclib -framework Foundation accessorextentcustom.m -o libAccessorExtentCustom.dylib -Wl,-no_function_starts
strip -x libAccessorExtentCustom.dylib

echo "==> 100 and 800 classes of 14 accessors (gen-manyaccessors.sh, -O1, ARC): objc's memory against the accessor count"
for classes in 100 800; do
  ./gen-manyaccessors.sh $classes > manyaccessors$classes.m
  xcrun clang -arch arm64 -O1 -fobjc-arc -dynamiclib -framework Foundation manyaccessors$classes.m -o libManyAccessors$classes.dylib
  rm manyaccessors$classes.m
done

echo "==> one-block accessors, synthesized and computed (accessorshapes.m, -O0, -O1, -Os, ARC)"
for level in O0 O1 Os; do
  xcrun clang -arch arm64 -$level -fobjc-arc -dynamiclib -framework Foundation accessorshapes.m -o libAccessorShapes.$level.dylib
done

echo "==> ivars the encoding types only in part: bitfields, char against BOOL (objcivartypes.m, -O1)"
xcrun clang -arch arm64 -O1 -dynamiclib -framework Foundation objcivartypes.m -o libObjCIvarTypes.dylib

echo "==> accessors with no verdict: past the decode prefix, outside __text (accessordeclined.m, -O1, ARC)"
xcrun clang -arch arm64 -O1 -fobjc-arc -dynamiclib -framework Foundation accessordeclined.m -o libAccessorDeclined.dylib

echo "==> a getter that returns a constant (constantgetter.m): custom, not synthesized"
xcrun clang -arch arm64 -O1 -dynamiclib -framework Foundation constantgetter.m -o libConstantGetter.dylib

echo "==> local types and constrained existentials (localtypes.swift, -O; strip -x drops the type symbols)"
xcrun swiftc -O -parse-as-library -emit-library localtypes.swift -module-name LocalTypes -o libLocalTypes.dylib
cp libLocalTypes.dylib libLocalTypes.stripped.dylib
strip -x libLocalTypes.stripped.dylib
# Its own install name: MachOSwiftSection keys per-image caches by install
# name and LC_UUID, so tests reading the original and this copy in parallel
# would share them. libLocalTypesPair keeps the shared key on purpose.
install_name_tool -id libLocalTypes.stripped.dylib libLocalTypes.stripped.dylib

echo "==> declarations against what the binary proves (interfacefacts.swift: -O, -Onone, -O without reflection metadata)"
xcrun swiftc -O -parse-as-library -emit-library interfacefacts.swift -module-name InterfaceFacts -o libInterfaceFacts.dylib
xcrun swiftc -Onone -parse-as-library -emit-library interfacefacts.swift -module-name InterfaceFacts -o libInterfaceFacts.Onone.dylib
xcrun swiftc -O -disable-reflection-metadata -parse-as-library -emit-library interfacefacts.swift -module-name InterfaceFacts -o libInterfaceFacts.noreflection.dylib

echo "==> a stripped copy and its original under an install name no other test loads (localtypes.swift, -O; strip -x)"
xcrun swiftc -O -parse-as-library -emit-library localtypes.swift -module-name LocalTypes -o libLocalTypesPair.dylib
cp libLocalTypesPair.dylib libLocalTypesPair.stripped.dylib
strip -x libLocalTypesPair.stripped.dylib

echo "==> a protocol requirement whose right-hand side is a generic type (protocolrhs.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library protocolrhs.swift -module-name ProtocolRHS -o libProtocolRHS.dylib

echo "==> local types whose anonymous contexts keep their mangled names, as Apple's cache images do (localtypes.swift, -O; strip -x)"
xcrun swiftc -O -parse-as-library -emit-library localtypes.swift -module-name LocalTypes -Xfrontend -enable-anonymous-context-mangled-names -o libLocalTypesNamed.dylib
cp libLocalTypesNamed.dylib libLocalTypesNamed.stripped.dylib
strip -x libLocalTypesNamed.stripped.dylib

echo "==> a section at an address with its top bit set: MachOKit reads the address as an Int (libReconstruction.dylib, moved by highsectionaddress.py)"
python3 -I highsectionaddress.py libReconstruction.dylib inputshape_highsection.shape

echo "==> a __text section without S_ATTR_PURE_INSTRUCTIONS: llvm-objdump prints it once more for each other code section (libObjCAggregateArgs.dylib, flag cleared by clearpureinstructions.py)"
python3 -I clearpureinstructions.py libObjCAggregateArgs.dylib libTextNotPure.dylib

echo "==> a __text without S_ATTR_PURE_INSTRUCTIONS and many symbols: llvm-objdump prints it from every symbol to its end, 2.5 million lines for 8,393 instructions (libReconstruction.dylib, flag cleared by clearpureinstructions.py)"
python3 -I clearpureinstructions.py libReconstruction.dylib libReconstructionNotPure.dylib

echo "==> a second code section without S_ATTR_PURE_INSTRUCTIONS: llvm-objdump repeats it the same way (libCodeSections.dylib, flag cleared on __realtime by clearpureinstructions.py)"
python3 -I clearpureinstructions.py libCodeSections.dylib libRealtimeNotPure.dylib __realtime

echo "==> a type no __swift5_types record lists (unrecordedtype.swift, -O -wmo; record removed by droptyperecord.py)"
xcrun swiftc -O -wmo -parse-as-library -emit-library unrecordedtype.swift -module-name UnrecordedType -o libUnrecordedType.dylib
python3 -I droptyperecord.py libUnrecordedType.dylib '_$s14UnrecordedType5InnerVMn'

echo "==> a class subscript getter's index argument (subscriptgetter.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name SubscriptGetter subscriptgetter.swift -o libSubscriptGetter.dylib

echo "==> requirements called through dispatch thunks (gaugekit.swift -O resilient, gaugeclient.swift -O)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -emit-module -module-name GaugeKit gaugekit.swift -o libGaugeKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name GaugeClient gaugeclient.swift -I . -L . -lGaugeKit -o libGaugeClient.dylib

echo "==> value-type method arguments: formal parameters, then self (valuemethod.swift, -O; strip -x leaves appendTwo unnamed)"
$SWIFTC -parse-as-library -O -emit-library -module-name ValueMethod valuemethod.swift -o libValueMethod.dylib
cp libValueMethod.dylib libValueMethod.stripped.dylib
strip -x libValueMethod.stripped.dylib

echo "==> a StaticString parameter's three words (statictext.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StaticText statictext.swift -o libStaticText.dylib

echo "==> a key path's subscript getter and setter helpers, whose names print the subscript's type (keypathhelper.swift, -Onone and -O)"
for level in Onone O; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name KPH keypathhelper.swift -o libKeyPathHelper.$level.dylib
done

echo "==> a store through a register a pre- or post-indexed store moved (writeback.s)"
$CLANG -arch arm64 -dynamiclib writeback.s -o libWriteback.dylib

echo "==> the mangled-name metadata helper and two look-alikes, stripped (mangledhelper.s)"
$CLANG -arch arm64 -dynamiclib mangledhelper.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libMangledHelper.dylib
cp libMangledHelper.dylib libMangledHelper.stripped.dylib
strip -x libMangledHelper.stripped.dylib

echo "==> the two pre-V2 mangled-name metadata helpers, stripped (oldmangledhelper.s)"
$CLANG -arch arm64 -dynamiclib oldmangledhelper.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libOldMangledHelper.dylib
cp libOldMangledHelper.dylib libOldMangledHelper.stripped.dylib
strip -x libOldMangledHelper.stripped.dylib

echo "==> a struct result buffer a runtime call overwrites through x8, or leaves (resultbuffer.swift + .s, -O)"
$CLANG -arch arm64 -c resultbuffer.s -o resultbuffer.o
$SWIFTC -parse-as-library -O -emit-library -module-name ResultBuffer resultbuffer.swift resultbuffer.o -o libResultBuffer.dylib
rm -f resultbuffer.o

echo "==> function signature specializations that drop a parameter (deadargs.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name DeadArgs deadargs.swift -o libDeadArgs.dylib

echo "==> an Int after parameters of fixed multi-word or unseeded footprint (entryfootprints.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name EntryFootprints entryfootprints.swift -o libEntryFootprints.dylib

echo "==> calls whose results span registers, one part used (multiresult.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MultiResult multiresult.swift -o libMultiResult.dylib

echo "==> a one-case enum parameter, zero-sized (onecase.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name OneCase onecase.swift -o libOneCase.dylib

echo "==> swift_dynamicCast's Bool result (dynamiccast.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name DynamicCast dynamiccast.swift -o libDynamicCast.dylib

echo "==> bridging from Objective-C in @objc thunks (objcbridge.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ObjCBridge objcbridge.swift -o libObjCBridge.dylib

echo "==> a throw that shares the normal return's ret (throwselect.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ThrowSelect throwselect.swift -o libThrowSelect.dylib

echo "==> a temporary parked in x20 before a callee with no self there (parkedself.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ParkedSelf parkedself.swift -o libParkedSelf.dylib

echo "==> 32-bit signed comparisons and a w sign-bit test (signed32.c, -O2)"
$CLANG -arch arm64 -O2 -dynamiclib -undefined dynamic_lookup signed32.c -o libSigned32.dylib

echo "==> Objective-C returns in v0, d0-d3 and through x8 (objcreturns.m, -O2)"
$CLANG -arch arm64 -O2 -fobjc-arc -dynamiclib -framework Foundation objcreturns.m -o libObjCReturns.dylib

echo "==> Objective-C results outside x0 after a last call (objcvreturns.m, -O2 and -O0)"
$CLANG -arch arm64 -O2 -fobjc-arc -dynamiclib -framework Foundation objcvreturns.m -o libObjCVReturns.dylib
$CLANG -arch arm64 -O0 -fobjc-arc -dynamiclib -framework Foundation objcvreturns.m -o libObjCVReturnsO0.dylib

echo "==> calls to async functions, direct and indirect results (asynccalls.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncCalls asynccalls.swift -o libAsyncCalls.dylib

echo "==> calls to unspecialized generic functions (genericcalls.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name GenericCalls genericcalls.swift -o libGenericCalls.dylib

echo "==> a generic specialization that drops its metatype argument, Tt (droppedmeta.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name DroppedMeta droppedmeta.swift -o libDroppedMeta.dylib

echo "==> specializations that drop arguments or propagate closures (droppedargs.swift, -O, -Osize, -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name DroppedArgs droppedargs.swift -o libDroppedArgs.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name DroppedArgs droppedargs.swift -o libDroppedArgs.Osize.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name DroppedArgs droppedargs.swift -o libDroppedArgs.Onone.dylib

echo "==> vector lane moves, ins and umov (vectorlanes.s)"
$CLANG -arch arm64 -dynamiclib vectorlanes.s -o libVectorLanes.dylib

echo "==> upper lanes of v8-v15 across calls, which AAPCS64 does not preserve (vectorcallclobber.s)"
$CLANG -arch arm64 -dynamiclib vectorcallclobber.s -o libVectorCallClobber.dylib

echo "==> a saved register's slot passed to a callback through d0 or v0.d[1] (fpaliascalls.s)"
$CLANG -arch arm64 -dynamiclib fpaliascalls.s -o libFPAlias.dylib

echo "==> Objective-C struct results read one field at a time (objc_send_results.m, -O2)"
$CLANG -arch arm64 -O2 -dynamiclib -lobjc objc_send_results.m -o libObjCSendResults.dylib

echo "==> packed SIMD forms of scalar opcodes (packedarithmetic.s)"
$CLANG -arch arm64 -dynamiclib packedarithmetic.s -o libPackedArithmetic.dylib

echo "==> explicit Void parameters, which take no register (voidarguments.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name VoidArguments voidarguments.swift -o libVoidArguments.dylib

echo "==> MOVI by arrangement and shift, LSL and MSL (vectorimmediates.s)"
$CLANG -arch arm64 -dynamiclib vectorimmediates.s -o libVectorImmediates.dylib

echo "==> selected vector lanes through calls and Q spills (selectedvectorlanes.s)"
$CLANG -arch arm64 -dynamiclib selectedvectorlanes.s -o libSelectedVectorLanes.dylib
echo "==> symbolic vector lanes retain their bit interpretation (vectorbits.s)"
$CLANG -arch arm64 -dynamiclib vectorbits.s -o libVectorBits.dylib
echo "==> prefix operands retain grouping before FP bit-pattern reads (floatpostfix.s)"
$CLANG -arch arm64 -dynamiclib floatpostfix.s -o libFloatPostfix.dylib
echo "==> exact NaN literals at half, single and double precision (build-nan-literals.swift)"
swift build-nan-literals.swift
echo "==> scalar floating literals retain width and domain (build-fp-pools.swift)"
swift build-fp-pools.swift
echo "==> half/GPR bit moves preserve low sixteen bits (build-half-moves.swift)"
swift build-half-moves.swift
echo "==> computed scalar FP widths and mode-independent raw views (build-fp-results.swift)"
swift build-fp-results.swift
echo "==> scalar FP arguments survive byte copies (build-fp-copies.swift, LLVM -O)"
swift build-fp-copies.swift
echo "==> scalar FP entry precision and undefined upper bits (build-fp-entries.swift, LLVM -O)"
swift build-fp-entries.swift

echo "==> scalar FP call precision, physical views and effect preservation (build-fp-returns.swift, LLVM -O)"
swift build-fp-returns.swift

echo "==> awaited FP result precision with native async frames (build-async-fp-returns.swift, LLVM -O)"
swift build-async-fp-returns.swift

echo "==> hidden async isolation arguments and native ABI controls (build-async-isolation.swift, all levels)"
swift build-async-isolation.swift

echo "==> fmov immediates in vector and half-precision registers (fpimmediates.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name FPImmediates fpimmediates.swift -o libFPImmediates.dylib

echo "==> scvtf and ucvtf from word and doubleword registers (intconvert.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name IntConvert intconvert.swift -o libIntConvert.dylib

echo "==> struct, SIMD and closure parameters (structargs.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StructArgs structargs.swift -o libStructArgs.dylib

echo "==> function-valued collection ABI, the > of -> in a generic argument (closurecollections.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ClosureCollections closurecollections.swift -o libClosureCollections.dylib

echo "==> standard-library value methods' self in x20 (stdself.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StdSelf stdself.swift -o libStdSelf.dylib

echo "==> float argument reads of signatureless C callees (floatreads.c, -O2)"
$CLANG -O2 -dynamiclib floatreads.c -o libFloatReads.dylib

echo "==> computed narrow integer results (narrowreturns.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name NarrowReturns narrowreturns.swift -o libNarrowReturns.dylib

echo "==> narrow C integer arguments read at their declared width (cnarrowargs.c, -O2)"
$CLANG -O2 -dynamiclib cnarrowargs.c -o libCNarrowArgs.dylib

echo "==> C format strings and printf arguments (cformat.c, -O2)"
$CLANG -O2 -dynamiclib cformat.c -o libCFormat.dylib

echo "==> closure-propagated call names and native controls (closprop.swift, -O/-Osize/-Onone, macOS 15)"
closure_render_sdk="$(xcrun --sdk macosx --show-sdk-path)"
$SWIFTC -sdk "$closure_render_sdk" -target arm64-apple-macosx15.0 -parse-as-library -O -emit-library -module-name ClosProp closprop.swift -o libClosProp.dylib
$SWIFTC -sdk "$closure_render_sdk" -target arm64-apple-macosx15.0 -parse-as-library -Osize -emit-library -module-name ClosProp closprop.swift -o libClosProp.Osize.dylib
$SWIFTC -sdk "$closure_render_sdk" -target arm64-apple-macosx15.0 -parse-as-library -Onone -emit-library -module-name ClosProp closprop.swift -o libClosProp.Onone.dylib

echo "==> generic and class metatype parameters (metatypeargs.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MetatypeArgs metatypeargs.swift -o libMetatypeArgs.dylib

echo "==> structs passed in their fields' registers (structlowering.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StructLowering structlowering.swift -o libStructLowering.dylib

echo "==> a call through two pointers the image fixes, read-only and writable (staticwitness.s)"
$CLANG -arch arm64 -dynamiclib staticwitness.s -o libStaticWitness.dylib

echo "==> value-witness calls on a metadata accessor's result (accessorwitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AccessorWitness accessorwitness.swift -o libAccessorWitness.dylib

echo "==> unspecialized generic functions' metadata and witnesses (genericwitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name GenericWitness genericwitness.swift -o libGenericWitness.dylib

echo "==> witness tables a constrained extension's method receives after Self's metadata, and controls (condwitness.swift, -Onone/-O)"
for opt in Onone O; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name CondWitness condwitness.swift -o libCondWitness.$opt.dylib
done

echo "==> class-method super through metaclasses, with a class and a metaclass superref swapped by hand (objc_super_meta.m, -O2)"
# +[MetaSub swappedClass] loads the class superref (SUP_REFS_.1) where
# clang loaded the metaclass's, -[MetaSub swappedInstance] the reverse.
xcrun clang -fobjc-arc -O2 -S objc_super_meta.m -o objc_super_meta_patched.s
awk '/^"\+\[MetaSub swappedClass\]":/ { fn = "class" }
     /^"-\[MetaSub swappedInstance\]":/ { fn = "instance" }
     /\.cfi_endproc/ { fn = "" }
     fn == "class" && /SUP_REFS_\$_@/ { sub(/SUP_REFS_\$_@/, "SUP_REFS_$_.1@"); toClass++ }
     fn == "instance" && /SUP_REFS_\$_\.1@/ { sub(/SUP_REFS_\$_\.1@/, "SUP_REFS_$_@"); toMeta++ }
     { print }
     END { if (toClass != 2 || toMeta != 2) exit 1 }' objc_super_meta_patched.s > objc_super_meta_patched.tmp.s
mv objc_super_meta_patched.tmp.s objc_super_meta_patched.s
xcrun clang -fobjc-arc -dynamiclib objc_super_meta_patched.s -framework Foundation -o libObjCSuperMeta.dylib

echo "==> calls through an inherited protocol's witness table, one and two hops, and controls (inheritedwitness.swift, -Onone/-O/-Osize)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name InheritedWitness inheritedwitness.swift -o libInheritedWitness.$opt.dylib
done
echo "==> controls: a non-base word on a witness table path, a requirement signature that disagrees with the base words, and a base protocol from another image (inheritedwitness.swift patched, inheritedremote.swift, -O)"
# callOne with its Base-table load moved to word 2, Child's own() method:
# a load through a method word is no base table. Both's second
# requirement-signature entry loses its key-argument flag, so one entry
# takes a table against two base-protocol words: bothOne and bothOther
# name nothing.
$SWIFTC -parse-as-library -O -S -module-name InheritedWitness inheritedwitness.swift -o inheritedwitness_patched.s
awk '/^_\$s16InheritedWitness7callOneySixAA5ChildRzlF:/ { inside = 1 }
     inside && !done && /ldr\tx1, \[x2, #8\]/ { sub(/#8\]/, "#16]"); done = 1 }
     /^_\$s16InheritedWitness4BothMp:/ { both = 1 }
     both && /^\t\.long\t128 / { keys++; if (keys == 2) { sub(/128/, "0"); flagged = 1; both = 0 } }
     { print }
     END { if (!done || !flagged) exit 1 }' inheritedwitness_patched.s > inheritedwitness_patched.tmp.s
mv inheritedwitness_patched.tmp.s inheritedwitness_patched.s
xcrun clang -dynamiclib -arch arm64 inheritedwitness_patched.s -o libInheritedWitnessPatched.dylib -L "$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -Wl,-undefined,dynamic_lookup
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name InheritedRemoteKit inheritedremotekit.swift -o libInheritedRemoteKit.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name InheritedRemote inheritedremote.swift -I . -L . -lInheritedRemoteKit -o libInheritedRemote.dylib

echo "==> value-witness calls on a demangling cache variable's metadata (codablewitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name CodableWitness codablewitness.swift -o libCodableWitness.dylib

echo "==> a value-witness call on metadata loaded from the GOT (gotwitness.s)"
$CLANG -arch arm64 -dynamiclib gotwitness.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libGOTWitness.dylib

echo "==> a generic class's value witnesses through self's metadata (classwitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ClassWitness classwitness.swift -o libClassWitness.dylib

echo "==> a generic class's isa kept across calls names its witnesses (spillwitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SpillWitness spillwitness.swift -o libSpillWitness.dylib

echo "==> the stack probe keeps the frame across dynamic allocations (chkstkwitness.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ChkstkWitness chkstkwitness.swift -o libChkstkWitness.dylib

echo "==> a system metadata accessor takes its key generic arguments only (accessorarity.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AccessorArity accessorarity.swift -o libAccessorArity.dylib

echo "==> x20 is self for a resilient system value type, not a frozen one (frozenself.s)"
$CLANG -arch arm64 -dynamiclib frozenself.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -framework Foundation -o libFrozenSelf.dylib

echo "==> a dynamic allocation of unknown size keeps the frame (unknownalloca.s)"
$CLANG -arch arm64 -dynamiclib unknownalloca.s -o libUnknownAlloca.dylib

echo "==> a stripped vtable accessor names no property (strippedaccessor.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StrippedAccessor strippedaccessor.swift -o libStrippedAccessor.dylib
cp libStrippedAccessor.dylib libStrippedAccessor.stripped.dylib
strip -x libStrippedAccessor.stripped.dylib

echo "==> a setter dispatch folds to its value as its type travels (setterfold.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SetterFold setterfold.swift -o libSetterFold.dylib

echo "==> a class inheriting from Objective-C reads its metadata through its masked isa (isamask.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name IsaMask isamask.swift -o libIsaMask.dylib

echo "==> a String return read from both of its words, x0 and x1 (stringreturns.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StringReturns stringreturns.swift -o libStringReturns.dylib

echo "==> generic class metadata with and without type packs (generic_class_packs.swift, -Onone/-O/-Osize)"
for level in Onone O Osize; do
    suffix=".$level"
    if [[ "$level" == O ]]; then suffix=""; fi
    $SWIFTC -target arm64-apple-macosx15.0 -parse-as-library -"$level" -emit-library \
        -module-name GenericClassPacks generic_class_packs.swift -o "libGenericClassPacks$suffix.dylib"
done

echo "==> one generic context of each trailing-record kind, for corrupting its kind word (descriptor_kinds.swift, -O; macOS 26 for the value parameter)"
$SWIFTC -target arm64-apple-macosx26.0 -parse-as-library -O -emit-library -module-name DescriptorKinds descriptor_kinds.swift -o libDescriptorKinds.dylib

echo "==> a generic class's protocol requirements through self's metadata (classprotowitness.swift, -O; resilient, and a fragile copy with no method descriptor symbols)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -module-name ClassProtoWitness classprotowitness.swift -o libClassProtoWitness.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassProtoWitness classprotowitness.swift -o libClassProtoWitness.fragile.dylib

echo "==> self's isa loaded before a loop and read after it (loopisa.swift, -O, resilient)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -module-name LoopIsa loopisa.swift -o libLoopIsa.dylib

echo "==> a String picked by a condition, one csel per word (stringselects.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name StringSelects stringselects.swift -o libStringSelects.dylib

echo "==> two selects that are no one String pick (string_selects.s)"
$CLANG -arch arm64 -dynamiclib string_selects.s -o libStringSelectsAsm.dylib

echo "==> a throwing function that hands on a throwing call's outcome (throwforward.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ThrowForward throwforward.swift -o libThrowForward.dylib

echo "==> forwards and near-forwards of a throwing call, by hand (throw_forward.s)"
$CLANG -arch arm64 -dynamiclib throw_forward.s -o libThrowForwardAsm.dylib

echo "==> a generic function's witness-table arguments (funcprotowitness.swift, -O, resilient)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -module-name FuncProtoWitness funcprotowitness.swift -o libFuncProtoWitness.dylib

echo "==> generic functions that pass fewer metadata arguments than parameters (metadatasource.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MetadataSource metadatasource.swift -o libMetadataSource.dylib
echo "==> the metadata arguments left when a class formal supplies some (classfulfill.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClassFulfill classfulfill.swift -o libClassFulfill.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassFulfill classfulfill.swift -o libClassFulfill.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClassFulfill classfulfill.swift -o libClassFulfill.size.dylib
echo "==> two selects on one load with memory written between them (selectstore.swift, select_store.s, -O)"
$CLANG -arch arm64 -c select_store.s -o select_store.o
$SWIFTC -parse-as-library -O -emit-library -module-name SelectStore selectstore.swift select_store.o -o libSelectStore.dylib
rm -f select_store.o

echo "==> a specialization that rewrites self's parameter takes no self in x20 (tfself.swift, tf_self.s, -O)"
$CLANG -arch arm64 -c tf_self.s -o tf_self.o
$SWIFTC -parse-as-library -O -emit-library -module-name TfSelf tfself.swift tf_self.o -o libTfSelf.dylib
rm -f tf_self.o

echo "==> a no-payload enum's self by address in x20 (resilientself.swift, resilient_self.s, -Onone, -O, -Osize, library evolution)"
$CLANG -arch arm64 -c resilient_self.s -o resilient_self.o
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -enable-library-evolution -emit-library -module-name ResilientSelf \
        resilientself.swift resilient_self.o -o libResilientSelf.$level.dylib
done
rm -f resilient_self.o

echo "==> a vtable call on self's class-typed field, and a same-named class from another module (fieldvtable.swift, fieldvtable_other.swift, -O, -Onone)"
for level in O Onone; do
    suffix=$([ $level = O ] && echo "" || echo ".Onone")
    rm -rf fvo_module && mkdir fvo_module
    $SWIFTC -parse-as-library -$level -emit-library -emit-module -module-name FieldVTableOther fieldvtable_other.swift \
        -emit-module-path fvo_module/FieldVTableOther.swiftmodule \
        -Xlinker -install_name -Xlinker @rpath/libFieldVTableOther$suffix.dylib -o libFieldVTableOther$suffix.dylib
    $SWIFTC -parse-as-library -$level -emit-library -module-name FieldVTable fieldvtable.swift -I fvo_module \
        -L . -lFieldVTableOther$suffix -Xlinker -rpath -Xlinker @loader_path -o libFieldVTable$suffix.dylib
done
rm -rf fvo_module

echo "==> requirement calls through an opaque existential argument's witness table (existentialwitness.swift, existential_unpassed.s, -O, -Onone, library evolution)"
$CLANG -arch arm64 -c existential_unpassed.s -o existential_unpassed.o
for variant in "O:" "Onone:.Onone" "O -enable-library-evolution:.resilient"; do
    flags=${variant%%:*}; suffix=${variant#*:}
    rm -rf ew_module && mkdir ew_module
    $SWIFTC -parse-as-library -$flags -emit-library -emit-module -module-name ExistentialWitness existentialwitness.swift existential_unpassed.o \
        -emit-module-path ew_module/ExistentialWitness.swiftmodule \
        -Xlinker -install_name -Xlinker @rpath/libExistentialWitness$suffix.dylib -o libExistentialWitness$suffix.dylib
    $SWIFTC -parse-as-library -$flags -emit-library -module-name ExistentialWitnessOracle existentialwitness_oracle.swift \
        -I ew_module -L . -lExistentialWitness$suffix -Xlinker -rpath -Xlinker @loader_path \
        -o libExistentialWitnessOracle$suffix.dylib
done
rm -rf ew_module existential_unpassed.o

echo "==> types fetched by mangled name, unstripped and stripped (mangledtypes.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MangledTypes mangledtypes.swift -o libMangledTypes.dylib
cp libMangledTypes.dylib libMangledTypes.stripped.dylib
strip -x libMangledTypes.stripped.dylib

echo "==> imported C enum and option set parameters (importedenum.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ImportedEnum importedenum.swift -o libImportedEnum.dylib

echo "==> tables in __text that LC_FUNCTION_STARTS marks (datastarts.s, stripped)"
$CLANG -arch arm64 -dynamiclib datastarts.s -o libDataStarts.dylib
strip -x libDataStarts.dylib

echo "==> value witnesses IRGen fills with shared helpers (sharedwitness.swift, -O; strip -x copy)"
$SWIFTC -parse-as-library -O -emit-library -module-name SharedWitness sharedwitness.swift -o libSharedWitness.dylib
cp libSharedWitness.dylib libSharedWitness.stripped.dylib
strip -x libSharedWitness.stripped.dylib

echo "==> async class methods and an async witness: descriptors lead to async function pointers (asyncmethods.swift, -O; strip -x copy)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncMethods asyncmethods.swift -o libAsyncMethods.opt.dylib
cp libAsyncMethods.opt.dylib libAsyncMethods.opt.stripped.dylib
strip -x libAsyncMethods.opt.stripped.dylib

echo "==> yielding accessors and witnesses: descriptors lead to coroutine function pointers (coroaccessors.swift, -O, CoroutineAccessors; strip -x copy)"
$SWIFTC -parse-as-library -O -emit-library -module-name CoroAccessors -enable-experimental-feature CoroutineAccessors \
    coroaccessors.swift -o libCoroAccessors.opt.dylib
cp libCoroAccessors.opt.dylib libCoroAccessors.opt.stripped.dylib
strip -x libCoroAccessors.opt.stripped.dylib

echo "==> calls into a body the linker folds under two signatures (foldedcalls.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name FoldedCalls foldedcalls.swift -o libFoldedCalls.dylib

echo "==> a call into a function whose address also carries linker marker symbols, as TinyCC emits (markersymbols.s)"
$CLANG -arch arm64 -dynamiclib markersymbols.s -o libMarkerSymbols.dylib

echo "==> a float's bit pattern compared as an integer (floatbits.swift, -O and -Onone): fmov x8, d0 reinterprets"
$SWIFTC -parse-as-library -O -emit-library -module-name FloatBits floatbits.swift -o libFloatBits.opt.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name FloatBits floatbits.swift -o libFloatBits.dylib
echo "==> bits reinterpreted between register files, with and without fmov (floatreinterpret.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name FloatReinterpret floatreinterpret.swift -o libFloatReinterpret.opt.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name FloatReinterpret floatreinterpret.swift -o libFloatReinterpret.dylib
echo "==> a Float's bits read at its own and at a wider width (floatbitswidth.s): fmov w0, s0 and fmov x0, d0"
$CLANG -arch arm64 -dynamiclib floatbitswidth.s -o libFloatBitsWidth.dylib

echo "==> async witness of another image's protocol: the resilient witness leads to a function pointer record (asyncwitness.swift, -O; strip -x copy)"
$SWIFTC -parse-as-library -O -emit-library -module-name AsyncWitness asyncwitness.swift -o libAsyncWitness.dylib
cp libAsyncWitness.dylib libAsyncWitness.stripped.dylib
strip -x libAsyncWitness.stripped.dylib

echo "==> private types' witnesses of another image's protocol, two under one name (privatewitness.swift, -O; strip -x copy)"
$SWIFTC -parse-as-library -O -emit-library -module-name PrivateWitness privatewitness.swift -o libPrivateWitness.dylib
cp libPrivateWitness.dylib libPrivateWitness.stripped.dylib
strip -x libPrivateWitness.stripped.dylib

echo "==> witnesses metadata reads but must not name: a generic type's, and bodies folded with a private type's (witnessnaming.swift, -O; strip -x copy)"
$SWIFTC -parse-as-library -O -emit-library -module-name WitnessNaming witnessnaming.swift -o libWitnessNaming.dylib
cp libWitnessNaming.dylib libWitnessNaming.stripped.dylib
strip -x libWitnessNaming.stripped.dylib

echo "==> a class parameter's fields in a free function (classparam.swift, classparamsmall.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClassParam classparam.swift -o libClassParam.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassParam classparam.swift -o libClassParam.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClassParam classparam.swift -o libClassParam.size.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name ClassParamSmall classparamsmall.swift -o libClassParamSmall.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassParamSmall classparamsmall.swift -o libClassParamSmall.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name ClassParamSmall classparamsmall.swift -o libClassParamSmall.size.dylib
echo "==> class parameters whose layout another module owns (classparamkit, classparamtwin, classparamclient, -O)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -emit-module -module-name ClassParamKit classparamkit.swift -o libClassParamKit.dylib
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name ClassParamTwin classparamtwin.swift -o libClassParamTwin.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name ClassParamClient classparamclient.swift -I . -L . -lClassParamKit -lClassParamTwin -o libClassParamClient.dylib

echo "==> segments at different VM-to-file slides: zero fill ends __DATA, slid segments follow (slidsegments.swift, -O, executable; slidsegments_c.c)"
$CLANG -arch arm64 -c slidsegments_zerofill.s -o slidsegments_zerofill.o
$CLANG -arch arm64 -c slidsegments_tail.s -o slidsegments_tail.o
$CLANG -arch arm64 -O1 -dynamiclib slidsegments_c.c slidsegments_zerofill.o -o slidsegments_c \
    -Wl,-rename_section,__DATA,__data,__DATA_DIRTY,__data -Wl,-sectcreate,__FONT_DATA,__blob,slidsegments_zerofill.s
$SWIFTC -O -module-name SlidSegments slidsegments.swift slidsegments_zerofill.o slidsegments_tail.o -o slidsegments \
    -Xlinker -rename_section -Xlinker __DATA -Xlinker __data -Xlinker __DATA_DIRTY -Xlinker __data \
    -Xlinker -rename_section -Xlinker __DATA -Xlinker __objc_selrefs -Xlinker __DATA_DIRTY -Xlinker __objc_selrefs \
    -Xlinker -rename_section -Xlinker __DATA_CONST -Xlinker __got -Xlinker __DATA_DIRTY -Xlinker __got \
    -Xlinker -rename_section -Xlinker __TEXT -Xlinker __swift5_fieldmd -Xlinker __SWIFT_FIELDS -Xlinker __swift5_fieldmd \
    -Xlinker -rename_section -Xlinker __TEXT -Xlinker __constg_swiftt -Xlinker __SWIFT_FIELDS -Xlinker __constg_swiftt \
    -Xlinker -rename_section -Xlinker __TEXT -Xlinker __const -Xlinker __SWIFT_FIELDS -Xlinker __const
echo "==> the same two linked alike without the zero fill: one slide, the oracle for the renders above (slidsegments_flat, slidsegments_c_flat)"
$CLANG -arch arm64 -O1 -dynamiclib slidsegments_c.c -DSLIDSEGMENTS_FLAT -o slidsegments_c_flat \
    -Wl,-rename_section,__DATA,__data,__DATA_DIRTY,__data -Wl,-sectcreate,__FONT_DATA,__blob,slidsegments_zerofill.s
$SWIFTC -O -module-name SlidSegments slidsegments.swift -o slidsegments_flat \
    -Xlinker -rename_section -Xlinker __DATA -Xlinker __data -Xlinker __DATA_DIRTY -Xlinker __data \
    -Xlinker -rename_section -Xlinker __DATA -Xlinker __objc_selrefs -Xlinker __DATA_DIRTY -Xlinker __objc_selrefs \
    -Xlinker -rename_section -Xlinker __DATA_CONST -Xlinker __got -Xlinker __DATA_DIRTY -Xlinker __got \
    -Xlinker -rename_section -Xlinker __TEXT -Xlinker __swift5_fieldmd -Xlinker __SWIFT_FIELDS -Xlinker __swift5_fieldmd \
    -Xlinker -rename_section -Xlinker __TEXT -Xlinker __constg_swiftt -Xlinker __SWIFT_FIELDS -Xlinker __constg_swiftt \
    -Xlinker -rename_section -Xlinker __TEXT -Xlinker __const -Xlinker __SWIFT_FIELDS -Xlinker __const
echo "==> both stripped: names then come from metadata, through the pointers the slide moves (slidsegments_stripped, slidsegments_flat_stripped)"
cp slidsegments slidsegments_stripped
strip -x slidsegments_stripped 2>/dev/null || strip slidsegments_stripped
cp slidsegments_flat slidsegments_flat_stripped
strip -x slidsegments_flat_stripped 2>/dev/null || strip slidsegments_flat_stripped

echo "==> which register holds each parameter at entry (entryseedkit, entryseed, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -emit-module -module-name EntrySeedKit entryseedkit.swift -o libEntrySeedKit.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name EntrySeed entryseed.swift -I . -L . -lEntrySeedKit -o libEntrySeed.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name EntrySeed entryseed.swift -I . -L . -lEntrySeedKit -o libEntrySeed.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name EntrySeed entryseed.swift -I . -L . -lEntrySeedKit -o libEntrySeed.size.dylib

echo "==> folds strip hides (strippedfold.swift, -O, and a strip -x copy): one surviving name over a body others share"
$SWIFTC -parse-as-library -O -emit-library -module-name StrippedFold strippedfold.swift -o libStrippedFold.dylib
cp libStrippedFold.dylib libStrippedFold.stripped.dylib
strip -x libStrippedFold.stripped.dylib 2>/dev/null || strip libStrippedFold.stripped.dylib

echo "==> input shapes: x86_64, universal, relocatable objects, no LC_FUNCTION_STARTS, no code (inputshape*, -O and -O1)"
# Not .dylib: the suites that decode every fixture read .dylib files, and these are refused.
$SWIFTC -O -emit-library -target x86_64-apple-macos13 -module-name InputShape inputshape.swift -o inputshape_x86_64.shape
$SWIFTC -O -emit-library -target arm64-apple-macos13 -module-name InputShape inputshape.swift -o libInputShape.arm64.dylib
lipo -create libInputShape.arm64.dylib inputshape_x86_64.shape -output inputshape_universal.shape
$SWIFTC -O -c -parse-as-library -module-name InputShape inputshape.swift -o inputshape_swift.o
$CLANG -arch arm64 -O1 -c inputshape_c.c -o inputshape_c.o
$CLANG -arch arm64 -O1 -dynamiclib inputshape_c.c -o libInputShapeNoStarts.dylib -Wl,-no_function_starts
cp libInputShapeNoStarts.dylib libInputShapeNoStarts.stripped.dylib
strip -x libInputShapeNoStarts.stripped.dylib
$CLANG -arch arm64 -dynamiclib inputshape_empty.c -o inputshape_empty.shape

echo "==> variants:"
ls -la sample.debug sample.release sample.stripped libSample.dylib libSample.stripped.dylib libReconstruction.dylib
file sample.release

echo "==> recursive entry call effects and real stack reloads (summary_recursive_effects.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib summary_recursive_effects.s -o libRecursiveSummaryEffects.dylib

echo "==> conditional external tail effects, both paths and frame aliases (conditional_tail_effects.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib conditional_tail_effects.s -o libConditionalTailEffects.dylib

echo "==> a dylib with data and no code: LC_FUNCTION_STARTS is only zero padding (nocode.c, -O1)"
xcrun clang -arch arm64 -O1 -dynamiclib nocode.c -o libNoCode.dylib

echo "==> dup of a general register into a vector register, returned as a Double (dup_bits.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib dup_bits.s -o libDupBits.dylib

echo "==> tail branches to bodies that never write x0: a lone ret, a store, an add (passthrough_tail.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib passthrough_tail.s -o libPassthroughTail.dylib

echo "==> a non-local label inside a function, listed as a function start (label_split.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib label_split.s -o libLabelSplit.dylib

echo "==> a scalar in a callee-saved vector register across a call, stored whole (vector_preserve.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib vector_preserve.s -o libVectorPreserve.dylib

echo "==> calls through a register with arguments still in their entry registers (indirect_args.c, -O2)"
$CLANG -arch arm64 -O2 -dynamiclib indirect_args.c -o libIndirectArgs.dylib

echo "==> a struct's self after a method's formals and as a getter's words (valueself.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ValueSelf valueself.swift -o libValueSelf.dylib

echo "==> functions with no signature whose callers prove (or do not prove) their result (caller_proven.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib caller_proven.s -o libCallerProven.dylib

echo "==> value-witness calls through metadata a stripped generic function receives as an argument (argument_witness.swift, -O; strip -x)"
$SWIFTC -parse-as-library -O -emit-library -module-name ArgumentWitness argument_witness.swift -o libArgumentWitness.dylib
cp libArgumentWitness.dylib libArgumentWitness.stripped.dylib
strip -x libArgumentWitness.stripped.dylib

echo "==> a void value witness followed by a call that reads x0 (void_witness.s; links libswiftCore for the metadata bind)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib void_witness.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libVoidWitness.dylib

echo "==> value-witness loads whose call does or does not pass the metadata back (value_witness_args.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib value_witness_args.s -o libValueWitnessArgs.dylib

echo "==> value witnesses of an associated type's metadata in an unspecialized generic (associated_witness.swift, -O; strip -x)"
$SWIFTC -parse-as-library -O -emit-library -module-name AssociatedWitness associated_witness.swift -o libAssociatedWitness.dylib
cp libAssociatedWitness.dylib libAssociatedWitness.stripped.dylib
strip -x libAssociatedWitness.stripped.dylib

echo "==> protocol witness calls through a table swift_conformsToProtocol returned (protocol_witness.swift, -O; stripped; library evolution for method descriptors)"
$SWIFTC -parse-as-library -O -emit-library -module-name ProtocolWitness protocol_witness.swift -o libProtocolWitness.dylib
cp libProtocolWitness.dylib libProtocolWitness.stripped.dylib
strip -x libProtocolWitness.stripped.dylib
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -module-name ProtocolWitness protocol_witness.swift -o libProtocolWitness.resilient.dylib

echo "==> protocol witness calls through a hand-built descriptor, with and without (T, table) passed last (protocol_witness_args.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib protocol_witness_args.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libProtocolWitnessArgs.dylib

echo "==> possible frame reach after lost frame-pointer preservation (frame_may.s)"
$CLANG -arch arm64 -dynamiclib frame_may.s -o libFrameMay.dylib

echo "==> callee stack reuse invalidates facts below call-time sp (stack_lifetime.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib stack_lifetime.s -o libStackLifetime.dylib

echo "==> ARC identity requires its real provider (arc_identity_origin, -Onone/-O/-Osize)"
python3 build-arc-origin.py

echo "==> retain the original call result once with real objects (result_identity, -Onone/-O/-Osize)"
python3 build-result-identity.py
python3 build-result-identity.py --legacy-bindings
python3 build-result-identity.py --indirect-calls
python3 build-result-identity.py --legacy-bindings --indirect-calls

echo "==> an entry-register spill inside an escaped local is not an object boundary (frame_preserve_alias.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib frame_preserve_alias.s -o libFramePreserveAlias.dylib

echo "==> value self and direct/forwarded context self use different registers (self_register_role.swift + self_register_role.s, -O)"
SELF_REGISTER_ROLE_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c self_register_role.s -o "$SELF_REGISTER_ROLE_TMP/entry.o"
$SWIFTC -O -parse-as-library -emit-library -module-name SelfRole self_register_role.swift "$SELF_REGISTER_ROLE_TMP/entry.o" -o libSelfRegisterRole.dylib
rm -rf "$SELF_REGISTER_ROLE_TMP"

echo "==> signature-only receiver proofs without Swift mangling or metadata (entry_role_consumers.s)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib entry_role_consumers.s -o libEntryRoleConsumers.dylib

echo "==> preserve whole indirect-result producer order across effects (indirect_result_order.swift + .s, -Onone, -O and -Osize)"
INDIRECT_RESULT_ORDER_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c indirect_result_order.s -o "$INDIRECT_RESULT_ORDER_TMP/entry.o"
$SWIFTC -Onone -parse-as-library -emit-library -module-name IndirectOrder indirect_result_order.swift "$INDIRECT_RESULT_ORDER_TMP/entry.o" -o libIndirectResultOrder.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name IndirectOrder indirect_result_order.swift "$INDIRECT_RESULT_ORDER_TMP/entry.o" -o libIndirectResultOrder.opt.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name IndirectOrder indirect_result_order.swift "$INDIRECT_RESULT_ORDER_TMP/entry.o" -o libIndirectResultOrder.size.dylib
rm -rf "$INDIRECT_RESULT_ORDER_TMP"


echo "==> context receivers preserve one producer and its order (context_result_use.swift + .s, -Onone, -O and -Osize)"
CONTEXT_RESULT_USE_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c context_result_use.s -o "$CONTEXT_RESULT_USE_TMP/entry.o"
$SWIFTC -Onone -parse-as-library -emit-library -module-name SelfUse context_result_use.swift "$CONTEXT_RESULT_USE_TMP/entry.o" -o libContextResultUse.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name SelfUse context_result_use.swift "$CONTEXT_RESULT_USE_TMP/entry.o" -o libContextResultUse.opt.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name SelfUse context_result_use.swift "$CONTEXT_RESULT_USE_TMP/entry.o" -o libContextResultUse.size.dylib
rm -rf "$CONTEXT_RESULT_USE_TMP"


echo "==> complete body register outputs and caller-owned result aliases (callee_body_transfer.swift + .s, -Onone, -O and -Osize)"
CALLEE_BODY_TRANSFER_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c callee_body_transfer.s -o "$CALLEE_BODY_TRANSFER_TMP/entry.o"
$SWIFTC -Onone -parse-as-library -emit-library -module-name PlanAlias callee_body_transfer.swift "$CALLEE_BODY_TRANSFER_TMP/entry.o" -o libCalleeBodyTransfer.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name PlanAlias callee_body_transfer.swift "$CALLEE_BODY_TRANSFER_TMP/entry.o" -o libCalleeBodyTransfer.opt.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name PlanAlias callee_body_transfer.swift "$CALLEE_BODY_TRANSFER_TMP/entry.o" -o libCalleeBodyTransfer.size.dylib
rm -rf "$CALLEE_BODY_TRANSFER_TMP"


echo "==> caller-owned value-self can alias positive frame coordinates (caller_frame_alias.swift + .s, -Onone, -O and -Osize)"
CALLER_FRAME_ALIAS_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c caller_frame_alias.s -o "$CALLER_FRAME_ALIAS_TMP/entry.o"
$SWIFTC -Onone -parse-as-library -emit-library -module-name FrameSelf caller_frame_alias.swift "$CALLER_FRAME_ALIAS_TMP/entry.o" -o libCallerFrameAlias.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name FrameSelf caller_frame_alias.swift "$CALLER_FRAME_ALIAS_TMP/entry.o" -o libCallerFrameAlias.opt.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name FrameSelf caller_frame_alias.swift "$CALLER_FRAME_ALIAS_TMP/entry.o" -o libCallerFrameAlias.size.dylib
rm -rf "$CALLER_FRAME_ALIAS_TMP"

echo "==> a tuple stored as one struct field, passed directly (tuplefield.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name TupleField tuplefield.swift -o libTupleField.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name TupleField tuplefield.swift -o libTupleField.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name TupleField tuplefield.swift -o libTupleField.Osize.dylib
echo "==> an imported String method's receiver, after its formals (stringreceiverlabel.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ReceiverLabel stringreceiverlabel.swift -o libStringReceiverLabel.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ReceiverLabel stringreceiverlabel.swift -o libStringReceiverLabel.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ReceiverLabel stringreceiverlabel.swift -o libStringReceiverLabel.Osize.dylib
echo "==> a String formal of an extension's member that no register shows (extformal.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ExtFormal extformal.swift -o libExtFormal.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ExtFormal extformal.swift -o libExtFormal.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ExtFormal extformal.swift -o libExtFormal.Osize.dylib

echo "==> a call to an extension's member with a leftover argument register (extceiling.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ExtCeiling extceiling.swift -o libExtCeiling.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ExtCeiling extceiling.swift -o libExtCeiling.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ExtCeiling extceiling.swift -o libExtCeiling.Osize.dylib
echo "==> a register the caller left after a subscript setter's value and indices (subscriptleftover.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name SubscriptLeftover subscriptleftover.swift -o libSubscriptLeftover.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name SubscriptLeftover subscriptleftover.swift -o libSubscriptLeftover.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name SubscriptLeftover subscriptleftover.swift -o libSubscriptLeftover.Osize.dylib
echo "==> Imported receiver ABI and unchanged ordinary self (imported_receiver.swift/.s, -Onone/-O/-Osize)"
IMPORTED_RECEIVER_TMP=$(mktemp -d)
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c imported_receiver.s -o "$IMPORTED_RECEIVER_TMP/entry.o"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ImportedSelf imported_receiver.swift "$IMPORTED_RECEIVER_TMP/entry.o" -o libImportedReceiver.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ImportedSelf imported_receiver.swift "$IMPORTED_RECEIVER_TMP/entry.o" -o libImportedReceiver.opt.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ImportedSelf imported_receiver.swift "$IMPORTED_RECEIVER_TMP/entry.o" -o libImportedReceiver.size.dylib
rm -rf "$IMPORTED_RECEIVER_TMP"


echo "==> compare-and-branch reads w/x views of full-width results (compare_branch_width.s, C oracle -O0/-O2/-Os)"
for COMPARE_BRANCH_LEVEL in O0 O2 Os; do
    $CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib compare_branch_width.s \
        -Wl,-install_name,@rpath/libCompareBranchWidth.$COMPARE_BRANCH_LEVEL.dylib \
        -o libCompareBranchWidth.$COMPARE_BRANCH_LEVEL.dylib
    cp libCompareBranchWidth.$COMPARE_BRANCH_LEVEL.dylib libCompareBranchWidth.$COMPARE_BRANCH_LEVEL.stripped.dylib
    strip -x libCompareBranchWidth.$COMPARE_BRANCH_LEVEL.stripped.dylib
    $CLANG -arch arm64 -mmacosx-version-min=15.0 -$COMPARE_BRANCH_LEVEL compare_branch_width_native.c \
        -L. -lCompareBranchWidth.$COMPARE_BRANCH_LEVEL -Wl,-rpath,@executable_path \
        -o compare-branch-width-$COMPARE_BRANCH_LEVEL-oracle
done

echo "==> named C prototypes need their real ABI provider (named_abi_*, -Onone/-O/-Osize)"
python3 build-named-abi-contracts.py

echo "==> named result conventions need provider evidence (named_buffer_*, all Swift levels)"
python3 build-named-result-buffers.py

echo "==> projection effects require actual helper bodies (boxed_projection_*, C drivers -O0/-O2/-Os)"
python3 build-boxed-projection-contracts.py

echo "==> projection results retain caller-memory aliases (projection_return_alias_*, C drivers -O0/-O2/-Os)"
python3 build-projection-return-alias.py

echo "==> C integer formals consume their declared bits (c_narrow_arguments.swift, -Onone/-O/-Osize)"
python3 build-c-narrow-arguments.py

echo "==> narrow integer results keep their source conversion (narrow_integer_return*.swift, -Onone/-O/-Osize)"
python3 build-narrow-integer-returns.py

echo "==> opposite-signedness Swift function/getter tails retain converted returns (swift_integer_tail_*.swift, -Onone/-O/-Osize)"
python3 build-swift-integer-tail-results.py

echo "==> Swift narrow formals consume proved bits across register/stack roles (swift_narrow_argument*.swift, -Onone/-O/-Osize)"
python3 build-swift-narrow-arguments.py

# Keep formal value/type lists aligned when integer receiver words become self.
echo "==> Swift receiver type-list alignment (own source, -Onone/-O/-Osize)"
python3 build-swift-receiver-type-list.py

# Prove outlined async context header setup without disabling the outliner.
echo "==> outlined async context headers (own source, -Onone/-O/-Osize)"
python3 build-async-outlined-context.py

echo "==> a loop entered at two blocks has no single counter start (sideentry.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SideEntry sideentry.swift -o libSideEntry.opt.dylib

echo "==> a module named like a generic parameter (shortmodule.swift as M, P3 and A, -O)"
for module in M P3 A; do
  $SWIFTC -parse-as-library -O -emit-library -module-name $module shortmodule.swift -o libShortModule.$module.dylib
done

echo "==> a vtable call's receiver when the base body ignores self (slotreceiver.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SlotReceiver slotreceiver.swift -o libSlotReceiver.opt.dylib

echo "==> x21 as an ordinary callee-saved register in C (cx21.s)"
$CLANG -arch arm64 -dynamiclib cx21.s -o libCX21.dylib

echo "==> the shape of an async frame update through x22 in a synchronous function (x22update.s)"
$CLANG -arch arm64 -dynamiclib x22update.s -o libX22Update.dylib

echo "==> an async throwing function's shared exit: the rethrow split from the return, and four shapes that are not (asyncexitshapes.s)"
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup asyncexitshapes.s -o libAsyncExitShapes.dylib

echo "==> read-only data shaped like an async function pointer record: a C table, an unnamed datum, a spawn's operation, a record (asyncrecordshape.s)"
$CLANG -arch arm64 -dynamiclib asyncrecordshape.s -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswift_Concurrency -o libAsyncRecordShape.dylib

echo "==> a call whose result feeds only a declined overflow test (condconsume.s)"
$CLANG -arch arm64 -dynamiclib condconsume.s -o libCondConsume.dylib

echo "==> an outlined copy helper as the assignment it performs (outlinedcopy.swift, -Onone/-O/-Osize)"
for opt in Onone O Osize; do
  $SWIFTC -$opt -parse-as-library -emit-library -module-name OutlinedCopy outlinedcopy.swift -o libOutlinedCopy.$opt.dylib
done

echo "==> a generic metadata accessor's request and key arguments (accessorkeys.swift, -Onone/-O/-Osize)"
for opt in Onone O Osize; do
  $SWIFTC -$opt -parse-as-library -emit-library -module-name AccessorKeys accessorkeys.swift -o libAccessorKeys.$opt.dylib
done

echo "==> a private type's accessor named whole where its value is an argument (privatetypename.swift, -Onone/-O/-Osize)"
for opt in Onone O Osize; do
  $SWIFTC -$opt -parse-as-library -emit-library -module-name PrivateTypeName privatetypename.swift -o libPrivateTypeName.$opt.dylib
done

echo "==> a branch decided by another function's closure (foreignclosure.s)"
$CLANG -arch arm64 -dynamiclib foreignclosure.s -o libForeignClosure.dylib

echo "==> a run-time sized stack buffer left in x0 at the return (vlareturn.s)"
$CLANG -arch arm64 -dynamiclib vlareturn.s -o libVLAReturn.dylib

echo "==> compiler-rt 128-bit division helpers with reserved names (fullwidthdivide.swift, -O and -Osize)"
for o in O Osize; do
  $SWIFTC -parse-as-library -$o -emit-library -module-name FullWidthDivide fullwidthdivide.swift -o libFullWidthDivide.$o.dylib
done

echo "==> a leaf whose lap prints though nothing else about it is known (lapleaf.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name LapLeaf lapleaf.swift -o libLapLeaf.opt.dylib

echo "==> what a straight-line loop's registers hold after it: named, or declined where the register changed or another edge joins (lapexit.s)"
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup lapexit.s -o libLapExit.dylib

echo "==> straight-line loops that leave early: each piece of the lap says what it updates (lapearly.s)"
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup lapearly.s -o libLapEarly.dylib

echo "==> a value-type method taking self in x0, called with an unnamed x0 (bufferreceiver.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name BufferReceiver bufferreceiver.swift -o libBufferReceiver.opt.dylib

echo "==> specializations that only re-own their result, Return = Owned To Guaranteed (reownresult.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ReownResult reownresult.swift -o libReownResult.opt.dylib

echo "==> closures emitted at a generic function's abstraction and their forwarders (hofclosure.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name HofClosure hofclosure.swift -o libHofClosure.dylib

echo "==> subscript accessors: the setter's new value, the getter's self after its indices, the coroutine's buffer (subscriptabi.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SubscriptABI subscriptabi.swift -o libSubscriptABI.dylib

echo "==> a lazy witness table accessor's cache store of a hidden call's result (lazywitnesscache.swift, -O and -Onone)"
$SWIFTC -parse-as-library -O -emit-library -module-name LazyWitnessCache lazywitnesscache.swift -o libLazyWitnessCache.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name LazyWitnessCache lazywitnesscache.swift -o libLazyWitnessCache.Onone.dylib

echo "==> call argument layouts come from the callee's ABI, not leftover registers (layoutsound.swift over resilient layoutsoundbase.swift, -O)"
xcrun swiftc -O -parse-as-library -enable-library-evolution -emit-module -emit-library layoutsoundbase.swift \
    -module-name LayoutSoundBase -Xlinker -install_name -Xlinker @rpath/libLayoutSoundBase.dylib -o libLayoutSoundBase.dylib
xcrun swiftc -O -parse-as-library -emit-library layoutsound.swift -module-name LayoutSound -I . -L . -lLayoutSoundBase \
    -o libLayoutSound.dylib
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O2 -dynamiclib layoutsound_c.c -o libLayoutSoundC.dylib

echo "==> signature facts read from the mangled tree: local deallocators, throwing and constrained methods, tail calls to a subscript, an operator and an extension member (entitysignature.swift, -Onone and -O)"
for o in Onone O; do
  $SWIFTC -parse-as-library -$o -emit-library -module-name EntitySignature entitysignature.swift -o libEntitySignature.$o.dylib
done

echo "==> a cast from Any passes its source metadata's address point, a parenthesised sum (anymeta.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AnyMeta anymeta.swift -o libAnyMeta.O.dylib

echo "==> a no-payload enum constant passed to a call is its case's tag, not its raw value (enumargs.swift, -Onone and -O)"
for opt in Onone O; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name EnumArgs enumargs.swift -o libEnumArgs.$opt.dylib
done

echo "==> a no-payload enum method takes self's tag after its formals, and a mutating one behind x20 (enumself.swift, -Onone, -O and -Osize)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name EnumSelf enumself.swift -o libEnumSelf.$opt.dylib
done

echo "==> a payload enum of one word is one integer register, and one with a tag byte or one case is not (wordenum.swift, -Onone and -O)"
for opt in Onone O; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name WordEnum wordenum.swift -o libWordEnum.$opt.dylib
done

echo "==> Objective-C super init adoption through ARC locals and strong stores (objc_super_local.m, -O0, -O1 and -Os, ARC and MRC)"
for opt in O0 O1 Os; do
  $CLANG -$opt -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation objc_super_local.m -o libObjCSuperLocal.ARC.$opt.dylib
  $CLANG -$opt -fno-objc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation objc_super_local.m -o libObjCSuperLocal.MRC.$opt.dylib
done

echo "==> consuming value-self scalar snapshots cross deinit calls (arc_value_self_snapshot.swift, -Onone, -O and -Osize; native oracle)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name ARCSnapshot arc_value_self_snapshot.swift -o libARCValueSelf.$opt.dylib
done
$CLANG -arch arm64 -O2 arc_value_self_oracle.c -o arc-value-self-oracle

echo "==> other scalar value-self entry snapshots across deinit calls (arc_snapshot_other_fields.swift, -Onone/-O/-Osize)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name ARCSnapshotOther arc_snapshot_other_fields.swift -o libARCSnapshotOther.$opt.dylib
done

echo "==> boxed Objective-C BOOL literals through exact CoreFoundation GOT binds (objcliteralboolean.m, -O0 and -Os)"
for opt in O0 Os; do
  $CLANG -$opt -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation -mmacosx-version-min=14.0 objcliteralboolean.m -o libObjCLiteralBoolean.$opt.dylib
done
$CLANG -Os -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation -mmacosx-version-min=11.0 objcliteralboolean.m -o libObjCLiteralBooleanLegacy.Os.dylib
# The same symbol name from a library that is not CoreFoundation.
$CLANG -Os -dynamiclib objcliteralboolean_fake.c -install_name @rpath/libObjCLiteralFake.dylib -o libObjCLiteralFake.dylib
$CLANG -Os -fobjc-arc -dynamiclib -undefined dynamic_lookup objcliteralboolean_other.m libObjCLiteralFake.dylib -o libObjCLiteralBooleanOther.Os.dylib

echo "==> static Objective-C constant-string arrays (objcstaticarray.m, -O0/-O2/-Os)"
for opt in O0 O2 Os; do
  $CLANG -$opt -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation -mmacosx-version-min=14.0 objcstaticarray.m -o libObjCStaticArray.$opt.dylib
done

echo "==> static Objective-C constant-string dictionaries (objcstaticdictionary.m, -O0/-O2/-Os)"
for opt in O0 O2 Os; do
  $CLANG -$opt -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation -mmacosx-version-min=14.0 objcstaticdictionary.m -o libObjCStaticDictionary.$opt.dylib
done

echo "==> a pair result's members stored one word apart: hand-edited assembly (objcpairgap.s)"
$CLANG -dynamiclib -undefined dynamic_lookup -framework Foundation objcpairgap.s -o libObjCPairGap.dylib

echo "==> imported Objective-C async completion block and continuation (objcasynccompletion.swift, -Onone/-O/-Osize)"
$CLANG -c -fobjc-arc -O1 objcasynccompletion.m -o objcasynccompletion.o
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name ObjCAsyncCompletion \
      -import-objc-header objcasynccompletion.h objcasynccompletion.swift objcasynccompletion.o \
      -o libObjCAsyncCompletion.$opt.dylib
done

echo "==> imported async completion blocks with a success flag of either sense, and formals that are not one general register (objcasyncflag.swift, -Onone/-O/-Osize)"
$CLANG -c -fobjc-arc -O1 objcasyncflag.m -o objcasyncflag.o
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name ObjCAsyncFlag \
      -import-objc-header objcasyncflag.h objcasyncflag.swift objcasyncflag.o \
      -o libObjCAsyncFlag.$opt.dylib
done

echo "==> a loop over an awaited Objective-C completion-handler method: resume funclets the chain misses (asyncloopcount.swift, -Onone/-O)"
for opt in Onone O; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name AsyncLoopCount \
      -import-objc-header objcasynccompletion.h asyncloopcount.swift objcasynccompletion.o \
      -o libAsyncLoopCount.$opt.dylib
done

echo "==> enum tags stored to and compared in enum-typed fields (enumstore.swift, -Onone/-O/-Osize)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name EnumStore enumstore.swift -o libEnumStore.$opt.dylib
done

echo "==> Objective-C global block literals and false headers (objcglobalblocks.m, -O0/-O1/-O2/-Os; objcglobalblocks_other.c binds another library's class symbol)"
$CLANG -arch arm64 -O1 -fblocks -dynamiclib objcglobalblocks_support.c -o libObjCGlobalBlocksSupport.dylib -install_name @rpath/libObjCGlobalBlocksSupport.dylib
for opt in O0 O1 O2 Os; do
  $CLANG -arch arm64 -fobjc-arc -fblocks -$opt -dynamiclib -framework Foundation objcglobalblocks.m -L. -lObjCGlobalBlocksSupport -o libObjCGlobalBlocks.$opt.dylib
  strip -x -o libObjCGlobalBlocks.$opt.stripped.dylib libObjCGlobalBlocks.$opt.dylib
done
$CLANG -arch arm64 -O1 -dynamiclib objcglobalblocks_fakeruntime.c -o libObjCGlobalBlocksFakeRuntime.dylib -install_name @rpath/libObjCGlobalBlocksFakeRuntime.dylib
$CLANG -arch arm64 -O1 -dynamiclib objcglobalblocks_other.c -L. -lObjCGlobalBlocksFakeRuntime -o libObjCGlobalBlocksOther.dylib

echo "==> Objective-C stack block headers built by reaching frame stores (objcstackblocks.c, -O0/-O1/-Os)"
for opt in O0 O1 Os; do
  $CLANG -arch arm64 -$opt -fblocks -dynamiclib -undefined dynamic_lookup -mmacosx-version-min=14.0 objcstackblocks.c -o libObjCStackBlocks.$opt.dylib
done
$CLANG -arch arm64 -O1 -dynamiclib objcstackblocks_fake.c -install_name @rpath/libObjCStackBlocksFake.dylib -o libObjCStackBlocksFake.dylib
$CLANG -arch arm64 -O0 -fblocks -dynamiclib objcstackblocks_other.c -L. -lObjCStackBlocksFake -o libObjCStackBlocksOther.dylib

echo "==> super2 floating result with a known superclass declaration (objc_super_scale.m, -O0/-O2/-Os)"
for opt in O0 O2 Os; do
  $CLANG -fobjc-arc -$opt -dynamiclib -framework Foundation objc_super_scale.m -o libObjCSuperScale.$opt.dylib
done

echo "==> super sends whose objc_super pair is or is not super: legacy, wrong class, other receiver, a C function (objc_super_pair.m, -O0/-O2/-Os)"
for opt in O0 O2 Os; do
  $CLANG -fobjc-arc -$opt -dynamiclib -framework Foundation objc_super_pair.m -o libObjCSuperPair.$opt.dylib
done
$CLANG -arch arm64 -dynamiclib -framework Foundation objc_super_pair_patched.s -o libObjCSuperPairPatched.dylib

echo "==> an awaited typed-throws callee whose error goes through a buffer: five words, and the four-word and Double controls (indirecttypedawait.swift, -Onone, -O and -Osize)"
for opt in Onone O Osize; do
  $SWIFTC -parse-as-library -$opt -emit-library -module-name IndirectTypedAwait indirecttypedawait.swift -o libIndirectTypedAwait.$opt.dylib
done

echo "==> a signature-optimized method whose re-owned self is an ordinary argument after the formals, with Dead, Exploded, struct and throwing controls (thinself.swift, -O)"
$SWIFTC -O -emit-library -module-name ThinSelf thinself.swift -o libThinSelf.O.dylib

echo "==> a generic result filled by one initializeWithCopy through T's own witness table, and a Box<T> control (copyresult.swift, -Onone)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name CopyResult copyresult.swift -o libCopyResult.Onone.dylib
$CLANG -arch arm64 -dynamiclib copyresult_other.s -o libCopyResultOther.dylib
echo "==> initializeWithCopy's returned result pointer passed on to a call, and a control that passes nil (copyresult_escape.s, hand-assembled)"
$CLANG -arch arm64 -dynamiclib copyresult_escape.s -o libCopyResultEscape.dylib

echo "==> two closures that differ in a Double and an Int constant: the merged body's appended float and word (mergedfloatconst.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name MergedFloatConst mergedfloatconst.swift -o libMergedFloatConst.opt.dylib

echo "==> members an extension adds to Double, Float and Float16, called with a stale later register (floatself.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name FloatSelf floatself.swift -o libFloatSelf.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name FloatSelf floatself.swift -o libFloatSelf.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name FloatSelf floatself.swift -o libFloatSelf.Osize.dylib

echo "==> two generic wrappers that differ in a constant, specialized for Double and merged: the merged specialization's own entry (mergedspec.swift, -O and -Osize)"
$SWIFTC -parse-as-library -O -emit-library -module-name MergedSpec mergedspec.swift -o libMergedSpec.opt.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name MergedSpec mergedspec.swift -o libMergedSpec.size.dylib

echo "==> a @frozen struct beside a resilient one of the same storage, and their client (frozenkit.swift, frozenuse.swift, library evolution, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -enable-library-evolution -emit-library -emit-module -module-name FrozenKit frozenkit.swift \
        -Xlinker -install_name -Xlinker @rpath/libFrozenKit.$level.dylib -o libFrozenKit.$level.dylib
    $SWIFTC -parse-as-library -$level -emit-library -module-name FrozenUse frozenuse.swift \
        -I . -L . -lFrozenKit.$level -Xlinker -rpath -Xlinker @loader_path -o libFrozenUse.$level.dylib
done

echo "==> immutable Objective-C Double objects and near misses (objcstaticdouble.m, -O0/-O2/-Os)"
for opt in O0 O2 Os; do
  $CLANG -arch arm64 -$opt -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation objcstaticdouble.m -o libObjCStaticDouble.$opt.dylib
  strip -x libObjCStaticDouble.$opt.dylib
done
$CLANG -arch arm64 -O1 -dynamiclib objcstaticdouble_fake.c -o libObjCStaticDoubleFake.dylib -install_name @rpath/libObjCStaticDoubleFake.dylib
$CLANG -arch arm64 -Os -fobjc-arc -dynamiclib -undefined dynamic_lookup objcstaticdouble_other.m -L. -lObjCStaticDoubleFake -o libObjCStaticDoubleOther.Os.dylib
strip -x libObjCStaticDoubleOther.Os.dylib
$CLANG -arch arm64 -Os -fobjc-arc -dynamiclib -undefined dynamic_lookup -framework Foundation -Wl,-no_data_const objcstaticdouble.m -o libObjCStaticDoubleWritable.Os.dylib
strip -x libObjCStaticDoubleWritable.Os.dylib
$CLANG -arch arm64 -dynamiclib -undefined dynamic_lookup -framework Foundation objcstaticdouble_short.s -o libObjCStaticDoubleShort.dylib

echo "==> a specialization returning a generic struct of two fields, its first word used alone (generictwofield.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name GenericTwoField generictwofield.swift -o libGenericTwoField.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name GenericTwoField generictwofield.swift -o libGenericTwoField.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name GenericTwoField generictwofield.swift -o libGenericTwoField.Osize.dylib

echo "==> a C function returning a struct of two longs, its first member used alone beside callers that read the second (cpairresult.c, -O0, -O1 and -Os)"
xcrun clang -arch arm64 -O0 -dynamiclib cpairresult.c -o libCPairResult.O0.dylib
xcrun clang -arch arm64 -O1 -dynamiclib cpairresult.c -o libCPairResult.O1.dylib
xcrun clang -arch arm64 -Os -dynamiclib cpairresult.c -o libCPairResult.Os.dylib

echo "==> two async functions whose last resume funclet is one body, the second reaching it through a thunk (sharedresume.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SharedResume sharedresume.swift -o libSharedResume.opt.dylib

echo "==> three async functions with one last resume funclet, two of them reaching it through one thunk of two symbols (sharedresumethree.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name SharedResumeThree sharedresumethree.swift -o libSharedResumeThree.opt.dylib

echo "==> two modify accessors of function-typed properties whose resume halves are one body (resumename.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name ResumeName resumename.swift -o libResumeName.opt.dylib

echo "==> Float16? formals: one general register each, called with constants and passed on (optionalfloat16.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name OptionalFloat16 optionalfloat16.swift -o libOptionalFloat16.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name OptionalFloat16 optionalfloat16.swift -o libOptionalFloat16.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name OptionalFloat16 optionalfloat16.swift -o libOptionalFloat16.Osize.dylib

echo "==> a @convention(block) formal ahead of other formals, called and passed on (blockformal.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name BlockFormal blockformal.swift -o libBlockFormal.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name BlockFormal blockformal.swift -o libBlockFormal.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name BlockFormal blockformal.swift -o libBlockFormal.Osize.dylib

echo "==> an Optional scalar whose callee never reads the payload, called with the tag alone at -O (optionalunreadpayload.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name OptionalUnreadPayload optionalunreadpayload.swift -o libOptionalUnreadPayload.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name OptionalUnreadPayload optionalunreadpayload.swift -o libOptionalUnreadPayload.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name OptionalUnreadPayload optionalunreadpayload.swift -o libOptionalUnreadPayload.Osize.dylib

echo "==> a metatype cast to a generic system type instantiated with a forwarded parameter (genericmetatypecast.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name GenericMetatypeCast genericmetatypecast.swift -o libGenericMetatypeCast.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name GenericMetatypeCast genericmetatypecast.swift -o libGenericMetatypeCast.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name GenericMetatypeCast genericmetatypecast.swift -o libGenericMetatypeCast.Osize.dylib

echo "==> single-payload enums of one word-sized scalar and a tag byte, beside a class payload and two payload cases (wordtagenum.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name WordTagEnum wordtagenum.swift -o libWordTagEnum.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name WordTagEnum wordtagenum.swift -o libWordTagEnum.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name WordTagEnum wordtagenum.swift -o libWordTagEnum.Osize.dylib

echo "==> payload enums with several word-scalar payload cases, beside a class payload and narrow payloads (twopayloadenum.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name TwoPayloadEnum twopayloadenum.swift -o libTwoPayloadEnum.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name TwoPayloadEnum twopayloadenum.swift -o libTwoPayloadEnum.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name TwoPayloadEnum twopayloadenum.swift -o libTwoPayloadEnum.Osize.dylib

echo "==> a generic result copied on the success path only, the throw sharing its ret at -O (outcomeresult.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name OutcomeResult outcomeresult.swift -o libOutcomeResult.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name OutcomeResult outcomeresult.swift -o libOutcomeResult.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name OutcomeResult outcomeresult.swift -o libOutcomeResult.Osize.dylib

echo "==> a copied block's invoke beside calls through the same load that are not one (blockinvoke.c, -O0, -O1 and -Os, and arm64e -O1; blockinvoke_own.c, -O1)"
$CLANG -arch arm64 -O0 -dynamiclib blockinvoke.c -o libBlockInvoke.O0.dylib
$CLANG -arch arm64 -O1 -dynamiclib blockinvoke.c -o libBlockInvoke.O1.dylib
$CLANG -arch arm64 -Os -dynamiclib blockinvoke.c -o libBlockInvoke.Os.dylib
$CLANG -arch arm64e -O1 -dynamiclib blockinvoke.c -o libBlockInvoke.arm64e.dylib
$CLANG -arch arm64 -O1 -dynamiclib blockinvoke_own.c -o libBlockInvokeOwn.dylib

echo "==> two await results joined with another value kept across the first await, so the child context is spilled (awaitdiamond.swift, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitDiamond awaitdiamond.swift -o libAwaitDiamond.opt.dylib

echo "==> a @convention(c) function pointer formal ahead of other formals, called and passed on (cfunctionpointer.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name CFunctionPointer cfunctionpointer.swift -o libCFunctionPointer.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CFunctionPointer cfunctionpointer.swift -o libCFunctionPointer.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name CFunctionPointer cfunctionpointer.swift -o libCFunctionPointer.Osize.dylib

echo "==> one generic tuple-result buffer ahead of call formals, with ABI decline controls (tuplecall_provider.swift, tuplecall_client.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -emit-module -module-name Prov tuplecall_provider.swift \
        -o libTupleCallProvider.$level.dylib
    $SWIFTC -parse-as-library -$level -emit-library -module-name Cli -I . -L . -lTupleCallProvider.$level \
        tuplecall_client.swift -o libTupleCallClient.$level.dylib
done

echo "==> reabstraction thunk names through a partial apply forwarder (reabstractionname.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name Repro reabstractionname.swift \
        -o libReabstractionName.$level.dylib
done

echo "==> a stack-promoted object's last release runs its deinit (stackrelease.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name StackRelease stackrelease.swift \
        -o libStackRelease.$level.dylib
done

echo "==> a release of libswiftCore's swift_initStackObject result, beside a library that only shares its name (stackreleaseclient.c, stackreleasefake.c, clang -O1)"
$CLANG -O1 -dynamiclib stackreleasefake.c -install_name @rpath/libStackReleaseFake.dylib -o libStackReleaseFake.dylib
$CLANG -O1 -dynamiclib stackreleaseclient.c -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore -o libStackReleaseCore.dylib
$CLANG -O1 -dynamiclib stackreleaseclientfake.c -L. -lStackReleaseFake -L"$(xcrun --show-sdk-path)/usr/lib/swift" -lswiftCore \
    -o libStackReleaseFakeClient.dylib

echo "==> a SIMD2<Float> in one vector register, the formals after it placed (simdtwo.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name SIMDTwo simdtwo.swift -o libSIMDTwo.$level.dylib
done

echo "==> a resilient struct in a module with no other library-evolution symbol, and its plain twin (privateresilient.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -enable-library-evolution -module-name PrivRes privateresilient.swift \
        -o libPrivateResilient.$level.dylib
done
$SWIFTC -parse-as-library -O -emit-library -module-name PrivRes privateresilient.swift -o libPrivateResilientPlain.dylib

echo "==> a yielding borrow/mutate ramp yields at each ret, also split on x23 under corocc (coroyield.swift, -Onone; -O with -enable-arm64-corocc)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name CoroYield -enable-experimental-feature CoroutineAccessors \
    coroyield.swift -o libCoroYield.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CoroYield -enable-experimental-feature CoroutineAccessors \
    -Xfrontend -enable-arm64-corocc coroyield.swift -o libCoroYield.cc.O.dylib
echo "==> a yield_many coroutine yields at its ramp and again at its first continuation (yieldmany.sil, -O)"
$SWIFTC -parse-as-library -O -emit-library -module-name YieldMany -Xlinker -undefined -Xlinker dynamic_lookup \
    yieldmany.sil -o libYieldMany.dylib
echo "==> a coroutine accessor's ramp yields at its ret, beside a field yield and a plain getter (coroutineramp.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name CoroRamp coroutineramp.swift -o libCoroutineRamp.$level.dylib
done

echo "==> a dynamic member's call keeps its receiver though the original body ignores it (dynamicreplace.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name DynRepl dynamicreplace.swift -o libDynamicReplace.$level.dylib
done

echo "==> a same-type extension's method takes no Self metadata (sametypeext.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name SameTypeExt sametypeext.swift -o libSameTypeExt.$level.dylib
done

echo "==> a back-deployment thunk takes its function's arguments, not its caller's registers (backdeploylib.swift, backdeploy.swift, macOS 15 target, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -O -enable-library-evolution -emit-library -emit-module -module-name BackDeployLib \
    -target arm64-apple-macosx15.0 backdeploylib.swift -o libBackDeployLib.dylib
for level in Onone O Osize; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name BackDeploy -target arm64-apple-macosx15.0 \
        -I . -L . -lBackDeployLib backdeploy.swift -o libBackDeploy.$level.dylib
done

echo "==> a return keeps what x0 holds when callers read only x0 and a forwarded x21 (undecidedresult.c, -O1)"
$CLANG -O1 -dynamiclib -undefined dynamic_lookup undecidedresult.c -o libUndecidedResult.dylib

echo "==> a store through a register an mrs wrote names the system register (sysregstore.s)"
$CLANG -arch arm64 -dynamiclib sysregstore.s -o libSysRegStore.dylib

echo "==> a vtable call through a class parameter whose class has no stored property (emptyclassdispatch.swift, -Onone/-O/-Osize, and library evolution)"
for level in Onone O Osize; do
    $SWIFTC -$level -emit-library -module-name EmptyClass emptyclassdispatch.swift -o libEmptyClassDispatch.$level.dylib
done
$SWIFTC -O -enable-library-evolution -emit-library -module-name EmptyClass emptyclassdispatch.swift -o libEmptyClassDispatch.resilient.dylib

echo "==> value witnesses that return a value keep what x0 holds at a return (witnessreturn.swift, -O)"
$SWIFTC -O -emit-library -module-name WitnessReturn witnessreturn.swift -o libWitnessReturn.dylib

echo "==> a partial-apply forwarder takes only its closure's formals (forwarderformals.swift, -Osize)"
$SWIFTC -Osize -emit-library -module-name ForwarderFormals forwarderformals.swift -o libForwarderFormals.Osize.dylib

echo "==> a body floor that may read more ends in an unknown tail (blockthunk.swift, -Onone)"
$SWIFTC -Onone -emit-library -module-name BlockThunk blockthunk.swift -o libBlockThunk.dylib

echo "==> a key path index equality operator returns a value (keypathops.swift, -Onone and -O)"
$SWIFTC -Onone -emit-library -module-name KeyPathOps keypathops.swift -o libKeyPathOps.dylib
$SWIFTC -O -emit-library -module-name KeyPathOps keypathops.swift -o libKeyPathOps.O.dylib

echo "==> an Objective-C method imported as throwing, by BOOL and by nil result, and an NSError** that is data (foreignerror.h/.m/.swift, -Onone and -O)"
$CLANG -O1 -fobjc-arc -mmacosx-version-min=15.0 -c foreignerror.m -o foreignerror.o
$SWIFTC -Onone -emit-library -module-name ForeignError -import-objc-header foreignerror.h foreignerror.swift foreignerror.o -o libForeignError.dylib
$SWIFTC -O -emit-library -module-name ForeignError -import-objc-header foreignerror.h foreignerror.swift foreignerror.o -o libForeignError.O.dylib
rm -f foreignerror.o

echo "==> a throwing Swift method exported to Objective-C: the thunk's error-out store and failure sentinel (exportedthrows.swift, -Onone and -O)"
$SWIFTC -Onone -emit-library -module-name ExportedThrows exportedthrows.swift -o libExportedThrows.dylib
$SWIFTC -O -emit-library -module-name ExportedThrows exportedthrows.swift -o libExportedThrows.O.dylib

echo "==> Swift calling a C++ struct's member, static and free functions through C++ interop (cxxmember/, cxxmemberuse.swift, -Onone and -O)"
xcrun clang++ -arch arm64 -c -O1 cxxmember/cxxmember.cpp -o cxxmember/cxxmember.o
for level in Onone O; do
  $SWIFTC -$level -cxx-interoperability-mode=default -I cxxmember -emit-library -module-name CxxMemberUse cxxmemberuse.swift cxxmember/cxxmember.o -o libCxxMemberUse.$level.dylib
done

echo "==> Swift constructing, copying and destroying C++ values with nontrivial lifetimes, and a virtual call through a second base (cxxlife/, cxxlifeuse.swift, -Onone and -O)"
xcrun clang++ -arch arm64 -std=c++17 -c -O1 cxxlife/cxxlife.cpp -o cxxlife/cxxlife.o
for level in Onone O; do
  $SWIFTC -$level -cxx-interoperability-mode=default -I cxxlife -emit-library -module-name CxxLifeUse cxxlifeuse.swift cxxlife/cxxlife.o -o libCxxLifeUse.$level.dylib
done

echo "==> @objc async methods exported with a completion handler: the thunk copies the block and starts a task, and the method's type encoding carries the block's extended signature (exportedasync.swift, -Onone, -O and -Osize)"
for level in Onone O Osize; do
  $SWIFTC -$level -emit-library -module-name ExportedAsync exportedasync.swift -o libExportedAsync.$level.dylib
done

echo "==> a distributed actor method's local implementation and its thunk, called from inside and outside the actor (distributedlocal.swift, -Onone and -O)"
$SWIFTC -Onone -emit-library -module-name DistributedLocal distributedlocal.swift -o libDistributedLocal.dylib
$SWIFTC -O -emit-library -module-name DistributedLocal distributedlocal.swift -o libDistributedLocal.O.dylib

echo "==> a _read accessor's scalar yield, and yields that are not one integer word loaded from self (readyield.swift, readyieldfake.s hand-written, -Onone and -O)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c readyieldfake.s -o readyieldfake.o
$SWIFTC -Onone -emit-library -module-name ReadYield readyield.swift readyieldfake.o -o libReadYield.dylib
$SWIFTC -O -emit-library -module-name ReadYield readyield.swift readyieldfake.o -o libReadYield.O.dylib
rm -f readyieldfake.o

echo "==> a caller resuming a _modify accessor: normal, abort and two nested accesses, beside hand-written calls that are no resume (cororesume.swift, cororesumefake.s, -Onone and -O)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c cororesumefake.s -o cororesumefake.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name CoroResume cororesume.swift cororesumefake.o -o libCoroResume.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CoroResume cororesume.swift cororesumefake.o -o libCoroResume.O.dylib
rm -f cororesumefake.o

echo "==> a caller completing a yielding mutate access on its normal and throwing arms, beside hand-written calls that are no completion (corofinish.swift, corofinishfake.s, -Onone and -O)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c corofinishfake.s -o corofinishfake.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name CoroFinish -enable-experimental-feature CoroutineAccessors corofinish.swift corofinishfake.o -o libCoroFinish.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CoroFinish -enable-experimental-feature CoroutineAccessors corofinish.swift corofinishfake.o -o libCoroFinish.O.dylib
rm -f corofinishfake.o

echo "==> a yielding mutate accessor dispatched through a vtable slot that holds a coro record, beside code and async slots and hand-written near misses (corodesc.swift, corodescfake.s, -Onone and -O)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -c corodescfake.s -o corodescfake.o
$SWIFTC -parse-as-library -Onone -emit-library -module-name CoroDesc -enable-experimental-feature CoroutineAccessors corodesc.swift corodescfake.o -o libCoroDesc.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name CoroDesc -enable-experimental-feature CoroutineAccessors corodesc.swift corodescfake.o -o libCoroDesc.O.dylib
rm -f corodescfake.o

echo "==> the count of a native Array parameter read from its storage, beside arrays and words that are no such read (arraycount.swift, -O, -Osize, -Onone)"
xcrun swiftc -O -parse-as-library -emit-library arraycount.swift -module-name ArrayCount -o libArrayCount.dylib
xcrun swiftc -Osize -parse-as-library -emit-library arraycount.swift -module-name ArrayCount -o libArrayCount.Osize.dylib
xcrun swiftc -Onone -parse-as-library -emit-library arraycount.swift -module-name ArrayCount -o libArrayCount.Onone.dylib

echo "==> the count of a native Dictionary parameter read from its storage, beside dictionaries and words that are no such read (dictcount.swift, -O, -Osize, -Onone)"
xcrun swiftc -O -parse-as-library -emit-library dictcount.swift -module-name DictCount -o libDictCount.dylib
xcrun swiftc -Osize -parse-as-library -emit-library dictcount.swift -module-name DictCount -o libDictCount.Osize.dylib
xcrun swiftc -Onone -parse-as-library -emit-library dictcount.swift -module-name DictCount -o libDictCount.Onone.dylib

echo "==> the count of a native Set parameter read from its storage, beside sets and words that are no such read (setcount.swift, -O, -Osize, -Onone)"
xcrun swiftc -O -parse-as-library -emit-library setcount.swift -module-name SetCount -o libSetCount.dylib
xcrun swiftc -Osize -parse-as-library -emit-library setcount.swift -module-name SetCount -o libSetCount.Osize.dylib
xcrun swiftc -Onone -parse-as-library -emit-library setcount.swift -module-name SetCount -o libSetCount.Onone.dylib

echo "==> a dynamic function's link entry, read by its lookup and by a replacement in another image (dynreplbase.swift, dynreplprovider.swift, -O and -Onone)"
for level in O Onone; do
    $SWIFTC -parse-as-library -$level -emit-library -emit-module -module-name DynReplBase dynreplbase.swift -o libDynReplBase.$level.dylib
    $SWIFTC -parse-as-library -$level -emit-library -module-name DynReplProvider dynreplprovider.swift -I . -L . -lDynReplBase.$level -o libDynReplProvider.$level.dylib
    rm -f DynReplBase.swiftmodule DynReplBase.swiftdoc DynReplBase.swiftsourceinfo DynReplBase.abi.json
done
echo "==> dynamic functions replaced in their own image, the records naming each key directly, with thunk-shaped and entry-shaped bodies that are neither (dynreplsame.swift, dynreplraw.s, -O and -Onone)"
for level in O Onone; do
    $CLANG -arch arm64 -mmacosx-version-min=15.0 -c dynreplraw.s -o dynreplraw.o
    $SWIFTC -parse-as-library -$level -emit-library -module-name DynReplSame dynreplsame.swift dynreplraw.o -o libDynReplSame.$level.dylib
    rm -f dynreplraw.o
done
echo "==> a dynamic async function and yielding accessors replaced in their own image: the async record names an async function pointer (dynreplasync.swift, -O and -Onone)"
for level in O Onone; do
    $SWIFTC -parse-as-library -$level -emit-library -module-name DynReplAsync dynreplasync.swift -o libDynReplAsync.$level.dylib
done

echo "==> the count of a collection whose element is a struct or enum of the image, beside elements that prove nothing (valueelementcount.swift, -O and -Osize)"
xcrun swiftc -O -parse-as-library -emit-library valueelementcount.swift -module-name ValueElementCount -o libValueElementCount.dylib
xcrun swiftc -Osize -parse-as-library -emit-library valueelementcount.swift -module-name ValueElementCount -o libValueElementCount.Osize.dylib

echo "==> a C string referred to by address, as a call argument, by a byte read, through a data slot and through a constant string object, with look-alikes that are other strings (strxrefs.c, strxrefsobjc.m, strxrefsraw.s, -O1)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O1 -dynamiclib strxrefs.c strxrefsobjc.m strxrefsraw.s -framework CoreFoundation -o libStrXrefs.dylib

echo "==> a selector sent through its stub and through a selref, loaded without a send, and never loaded (selxrefs.m with stubs, selxrefsold.m without, selxrefsraw.s, -O1)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O1 -fobjc-msgsend-selector-stubs -c selxrefs.m -o selxrefs.o
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O1 -fno-objc-msgsend-selector-stubs -c selxrefsold.m -o selxrefsold.o
$CLANG -arch arm64 -mmacosx-version-min=15.0 -dynamiclib selxrefs.o selxrefsold.o selxrefsraw.s -framework Foundation -o libSelXrefs.dylib
rm -f selxrefs.o selxrefsold.o
echo "==> the same on arm64e, whose selector stubs end adrp x17; add; ldr x16, [x17]; braa x16, x17, with three stubs of that opening that are no send (selxrefsauth.s)"
$CLANG -arch arm64e -mmacosx-version-min=15.0 -O1 -fobjc-msgsend-selector-stubs -c selxrefs.m -o selxrefs.o
$CLANG -arch arm64e -mmacosx-version-min=15.0 -O1 -fno-objc-msgsend-selector-stubs -c selxrefsold.m -o selxrefsold.o
$CLANG -arch arm64e -mmacosx-version-min=15.0 -dynamiclib selxrefs.o selxrefsold.o selxrefsraw.s selxrefsauth.s -framework Foundation -o libSelXrefs.arm64e.dylib
rm -f selxrefs.o selxrefsold.o

echo "==> x0 left by a call's first argument at a return, beside results written after the call (staleresultregister.c, -O0 and -O1)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O0 -fno-stack-protector -dynamiclib staleresultregister.c -o libStaleResultRegister.O0.dylib
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O1 -fno-stack-protector -dynamiclib staleresultregister.c -o libStaleResultRegister.dylib

echo "==> stores to and addresses of defined global variables, with an interior store, a const, an aliased word and a stripped copy (globaldata.c, globaldataalias.s, -O1; globaldataswift.swift, -O)"
$CLANG -arch arm64 -mmacosx-version-min=15.0 -O1 -dynamiclib globaldata.c globaldataalias.s -o libGlobalData.dylib
cp libGlobalData.dylib libGlobalData.stripped.dylib && strip -x libGlobalData.stripped.dylib 2>/dev/null
$SWIFTC -O -emit-library -module-name GlobalDataSwift globaldataswift.swift -o libGlobalDataSwift.dylib

echo "==> a _read ramp yielding two integer words, and yields of three words, a computed piece, mixed banks and an address (multiyield.swift, -Onone and -O)"
$SWIFTC -Onone -emit-library -module-name MultiYield multiyield.swift -o libMultiYield.dylib
$SWIFTC -O -emit-library -module-name MultiYield multiyield.swift -o libMultiYield.O.dylib

echo "==> a key path index equality operator that ends one arm in a tail call (keypathstringindex.swift, -O and -Osize)"
$SWIFTC -O -emit-library -module-name KeyPathStringIndex keypathstringindex.swift -o libKeyPathStringIndex.O.dylib
$SWIFTC -Osize -emit-library -module-name KeyPathStringIndex keypathstringindex.swift -o libKeyPathStringIndex.Osize.dylib

echo "==> a function's value generic parameter prints with its let (valuegenerics.swift, -Onone)"
$SWIFTC -Onone -emit-library -module-name ValueGenerics valuegenerics.swift -o libValueGenerics.dylib

echo "==> a lazy witness table accessor returns the table (lazywitness.swift, -Onone)"
$SWIFTC -Onone -emit-library -module-name LazyWitness lazywitness.swift -o libLazyWitness.dylib

echo "==> a specialization header that is not a full signature says so (specheader.swift, -O)"
$SWIFTC -O -emit-library -module-name SpecHeader specheader.swift -o libSpecHeader.dylib

echo "==> a weak import tested by its address (weakaddress.c, -O2)"
xcrun clang -arch arm64 -O2 -dynamiclib -Wl,-U,_weakValue -Wl,-U,_weakFunction weakaddress.c -o libWeakAddress.dylib

echo "==> frame stores by why they are hidden: a save, a reloaded local, memory a call was given (escapedstore.c, -O2)"
xcrun clang -arch arm64 -O2 -fno-stack-protector -dynamiclib -Wl,-undefined,dynamic_lookup escapedstore.c -o libEscapedStore.dylib

echo "==> a field read before and after a store through a pointer that may alias it (pointerstorealias.swift, -O, exclusivity checks off so the loads are bare)"
xcrun swiftc -O -enforce-exclusivity=unchecked -parse-as-library -emit-library -module-name PointerStoreAlias pointerstorealias.swift -o libPointerStoreAlias.dylib

echo "==> a stored floating-point register, as it arrived and after it was written (fpstore.c, -O2)"
xcrun clang -arch arm64 -O2 -dynamiclib -Wl,-undefined,dynamic_lookup fpstore.c -o libFPStore.dylib

echo "==> a tail call from a function that returns one whole register, to callees of other and no declared types (tailwhole.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library -module-name TailWhole tailwhole.swift -Xlinker -undefined -Xlinker dynamic_lookup -o libTailWhole.dylib

echo "==> the runtime property setter as a tail call, on self and on another object (objcsetproperty.m, -O2)"
$CLANG -arch arm64 -O2 -fobjc-arc -dynamiclib -framework Foundation objcsetproperty.m -o libObjCSetProperty.dylib

echo "==> a function that ends in a branch to its merged body returns through it (mergedtail.swift, -O)"
xcrun swiftc -O -parse-as-library -emit-library -module-name MergedTail mergedtail.swift -o libMergedTail.dylib

echo "==> an imported symbol's address returned, stored and passed, beside its value (boundaddress.c, -O2)"
xcrun clang -arch arm64 -O2 -dynamiclib -Wl,-undefined,dynamic_lookup boundaddress.c -o libBoundAddress.dylib

echo "==> a result written after the last call in a function whose preserved registers nothing proves (asanresult.c, -O1, AddressSanitizer)"
xcrun clang -arch arm64 -O1 -fsanitize=address -dynamiclib asanresult.c -o libAsanResult.O1.dylib

echo "==> a tuple result with an address-only element takes its buffers in x0 (x1) ahead of the formals: entries and calls (leadingbuffers.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name LeadingBuffers leadingbuffers.swift -o libLeadingBuffers.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name LeadingBuffers leadingbuffers.swift -o libLeadingBuffers.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name LeadingBuffers leadingbuffers.swift -o libLeadingBuffers.Osize.dylib

echo "==> small value shapes: sdiv on UInt, a PartialKeyPath read, two integers that are not a small string, array-intrinsic lookalikes, array literals of bytes and of wide elements (valuesweep.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ValueSweep valuesweep.swift -o libValueSweep.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ValueSweep valuesweep.swift -o libValueSweep.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ValueSweep valuesweep.swift -o libValueSweep.Osize.dylib

echo "==> classes under a resilient superclass of another image: a metadata header word is no vtable slot, and a stripped override of Foundation's method is not known to take an instance (foreignsuper.swift, -Onone, -O and -Osize, each also stripped)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ForeignSuper foreignsuper.swift -o libForeignSuper.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ForeignSuper foreignsuper.swift -o libForeignSuper.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ForeignSuper foreignsuper.swift -o libForeignSuper.Osize.dylib
for level in Onone O Osize; do
    cp libForeignSuper.$level.dylib libForeignSuper.$level.stripped.dylib
    strip -x libForeignSuper.$level.stripped.dylib
done

echo "==> a nested class's override accessors named from metadata after strip -x: the label has no property component (nestedoverride.swift, -Onone, -O and -Osize, each also stripped)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name NestedOverride nestedoverride.swift -o libNestedOverride.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name NestedOverride nestedoverride.swift -o libNestedOverride.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name NestedOverride nestedoverride.swift -o libNestedOverride.Osize.dylib
for level in Onone O Osize; do
    cp libNestedOverride.$level.dylib libNestedOverride.$level.stripped.dylib
    strip -x libNestedOverride.$level.stripped.dylib
done

echo "==> reflection names off: fields and cases with no name keep their offsets and tags and print no empty name (nonames.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -Xfrontend -disable-reflection-names -module-name NoNames nonames.swift -o libNoNames.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -Xfrontend -disable-reflection-names -module-name NoNames nonames.swift -o libNoNames.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -Xfrontend -disable-reflection-names -module-name NoNames nonames.swift -o libNoNames.Osize.dylib

echo "==> one store over two adjacent enum fields holds both tags and is no case of the first (spancase.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name SpanCase spancase.swift -o libSpanCase.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name SpanCase spancase.swift -o libSpanCase.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name SpanCase spancase.swift -o libSpanCase.Osize.dylib

echo "==> initializers that differ only in a label that is not an ASCII identifier (labelunicode.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name LabelUnicode labelunicode.swift -o libLabelUnicode.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name LabelUnicode labelunicode.swift -o libLabelUnicode.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name LabelUnicode labelunicode.swift -o libLabelUnicode.Osize.dylib

echo "==> raw identifiers that hold a comma, a bracket, a quote, a colon or a dot (labelraw.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name LabelRaw labelraw.swift -o libLabelRaw.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name LabelRaw labelraw.swift -o libLabelRaw.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name LabelRaw labelraw.swift -o libLabelRaw.Osize.dylib

echo "==> a closure in the initializer of a global of function type, called by name (initclosure.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name InitClosure initclosure.swift -o libInitClosure.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name InitClosure initclosure.swift -o libInitClosure.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name InitClosure initclosure.swift -o libInitClosure.Osize.dylib

echo "==> runtime entries that take an executor reference by value, two registers each: the job runners and an isolated deinit's report (executorwords.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ExecutorWords executorwords.swift -o libExecutorWords.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ExecutorWords executorwords.swift -o libExecutorWords.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ExecutorWords executorwords.swift -o libExecutorWords.Osize.dylib

echo "==> four shapes around a throw: the error edge of a call through a slot, a thrown call result, the hook's operand reloaded from a spill, a getter that throws (throwsites.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ThrowSites throwsites.swift -o libThrowSites.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ThrowSites throwsites.swift -o libThrowSites.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ThrowSites throwsites.swift -o libThrowSites.Osize.dylib

echo "==> an operator whose name has an angle after its first character, beside plain-named twins (opangle.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name OpAngle opangle.swift -o libOpAngle.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name OpAngle opangle.swift -o libOpAngle.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name OpAngle opangle.swift -o libOpAngle.Osize.dylib

echo "==> calls to functions named by raw identifiers, beside a plain-named twin (rawcall.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name RawCall rawcall.swift -o libRawCall.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name RawCall rawcall.swift -o libRawCall.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name RawCall rawcall.swift -o libRawCall.Osize.dylib

echo "==> a call to the initializer and a method of a type declared inside a function (localmember.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name LocalMember localmember.swift -o libLocalMember.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name LocalMember localmember.swift -o libLocalMember.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name LocalMember localmember.swift -o libLocalMember.Osize.dylib

echo "==> witness calls named by index and kind whose formals no general register shows (witnessopen.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name WitnessOpen witnessopen.swift -o libWitnessOpen.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name WitnessOpen witnessopen.swift -o libWitnessOpen.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name WitnessOpen witnessopen.swift -o libWitnessOpen.Osize.dylib

echo "==> a struct held by address that shares its simple name with a class: its first word is a field, not an isa (structnamesake.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name StructNamesake structnamesake.swift -o libStructNamesake.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name StructNamesake structnamesake.swift -o libStructNamesake.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name StructNamesake structnamesake.swift -o libStructNamesake.Osize.dylib

echo "==> a class method called through the vtable slot of a receiver that is not self: a parameter, a field, a call's result (virtualreceiver.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name VirtualReceiver virtualreceiver.swift -o libVirtualReceiver.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name VirtualReceiver virtualreceiver.swift -o libVirtualReceiver.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name VirtualReceiver virtualreceiver.swift -o libVirtualReceiver.Osize.dylib

echo "==> a module spelled as a type parameter: its types are no parameter's members, and the formals' words place the metadata and witness tables (modulelikeparam.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name M7 modulelikeparam.swift -o libM7.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name M7 modulelikeparam.swift -o libM7.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name M7 modulelikeparam.swift -o libM7.Osize.dylib

echo "==> a generic specialization of an existential-to-generic clone takes the concrete type's registers, not the printed existential's (existclone.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ExistClone existclone.swift -o libExistClone.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ExistClone existclone.swift -o libExistClone.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ExistClone existclone.swift -o libExistClone.Osize.dylib

echo "==> suspensions that tail-call the runtime with their arguments in registers: a continuation await and a throwing async let's get and finish (suspendwords.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name SuspendWords suspendwords.swift -o libSuspendWords.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name SuspendWords suspendwords.swift -o libSuspendWords.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name SuspendWords suspendwords.swift -o libSuspendWords.Osize.dylib

echo "==> a nonisolated(nonsending) function whose first hop is to the generic executor, a @concurrent callee inlined at its top (nonsendinghop.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -module-name NonsendingHop nonsendinghop.swift -o libNonsendingHop.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name NonsendingHop nonsendinghop.swift -o libNonsendingHop.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name NonsendingHop nonsendinghop.swift -o libNonsendingHop.Osize.dylib

echo "==> an await of another image's nonsending async getter, the isolation ahead of its index (awaitedgetterprovider.swift, awaitedgetter.swift, -Onone, -O and -Osize)"
$SWIFTC -parse-as-library -Onone -emit-library -emit-module -enable-upcoming-feature NonisolatedNonsendingByDefault -module-name AwaitedGetterProvider awaitedgetterprovider.swift -o libAwaitedGetterProvider.dylib
$SWIFTC -parse-as-library -Onone -emit-library -module-name AwaitedGetter awaitedgetter.swift -I . -L . -lAwaitedGetterProvider -o libAwaitedGetter.Onone.dylib
$SWIFTC -parse-as-library -O -emit-library -module-name AwaitedGetter awaitedgetter.swift -I . -L . -lAwaitedGetterProvider -o libAwaitedGetter.O.dylib
$SWIFTC -parse-as-library -Osize -emit-library -module-name AwaitedGetter awaitedgetter.swift -I . -L . -lAwaitedGetterProvider -o libAwaitedGetter.Osize.dylib

echo "==> a struct whose layout stops early, in registers: a sub-word field shares its register with the bytes after it (tailunit.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name TailUnit tailunit.swift -o libTailUnit.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name TailUnit tailunit.swift -o libTailUnit.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name TailUnit tailunit.swift -o libTailUnit.Osize.dylib

echo "==> a protocol extension member's call with more values than formals still has a receiver in x20 (protoextself.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name ProtoExtSelf protoextself.swift -o libProtoExtSelf.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name ProtoExtSelf protoextself.swift -o libProtoExtSelf.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name ProtoExtSelf protoextself.swift -o libProtoExtSelf.Osize.dylib

echo "==> a statement call to an extension member with no argument register tracked still says it takes one (floorstatement.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name FloorStatement floorstatement.swift -o libFloorStatement.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name FloorStatement floorstatement.swift -o libFloorStatement.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name FloorStatement floorstatement.swift -o libFloorStatement.Osize.dylib

echo "==> names that end in .read or .modify and are not coroutine ramps, beside ramps that are (yieldname.swift, -Onone, -O, -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name YieldName yieldname.swift -o libYieldName.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name YieldName yieldname.swift -o libYieldName.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name YieldName yieldname.swift -o libYieldName.Osize.dylib

echo "==> a default-argument generator's call with a leftover argument register (defaultgenleftover.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name DefaultGenLeftover defaultgenleftover.swift -o libDefaultGenLeftover.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name DefaultGenLeftover defaultgenleftover.swift -o libDefaultGenLeftover.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name DefaultGenLeftover defaultgenleftover.swift -o libDefaultGenLeftover.Osize.dylib

echo "==> an imported getter called with the caller's formals still in later argument registers (getterentrytail.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -module-name GetterEntryTail getterentrytail.swift -o libGetterEntryTail.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -module-name GetterEntryTail getterentrytail.swift -o libGetterEntryTail.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -module-name GetterEntryTail getterentrytail.swift -o libGetterEntryTail.Osize.dylib

echo "==> the addressor of another image's member variable: no proven argument and no proven self (memberaddressor.swift, -Onone, -O and -Osize)"
$SWIFTC -Onone -parse-as-library -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name MemberAddressor memberaddressor.swift -o libMemberAddressor.Onone.dylib
$SWIFTC -O -parse-as-library -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name MemberAddressor memberaddressor.swift -o libMemberAddressor.O.dylib
$SWIFTC -Osize -parse-as-library -emit-library -Xlinker -undefined -Xlinker dynamic_lookup -module-name MemberAddressor memberaddressor.swift -o libMemberAddressor.Osize.dylib
