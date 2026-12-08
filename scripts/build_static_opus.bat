@echo off
setlocal EnableDelayedExpansion

REM ============================================================
REM  Opus 1.6.1 static library builder for llvm-mingw (clang)
REM  Output: build\lib\libopus.a
REM  float / generic C + x86 SIMD (SSE / SSE2 / SSE4.1 / AVX2)
REM  with run-time CPU detection (RTCD). No DNN/DRED.
REM
REM  Usage:
REM    1) git checkout v1.6.1  (the source list below is 1.6.1's)
REM    2) Add llvm-mingw\bin to PATH (clang / llvm-ar / llvm-ranlib)
REM    3) Run:  build_static_opus.bat
REM  Override compiler:  set CC=x86_64-w64-mingw32-gcc
REM
REM  RTCD: all variants are compiled in; opus_select_arch() runs
REM  CPUID once at encoder/decoder init and dispatches to the best
REM  implementation the CPU supports. Old CPUs fall back to plain C.
REM
REM  IMPORTANT: -msse / -msse2 / -msse4.1 / -mavx -mfma -mavx2 are
REM  applied ONLY to the matching SIMD source files. Never add them
REM  to the global CFLAGS: the compiler would then emit those
REM  instructions in generic code too, crashing on older CPUs.
REM ============================================================

if "%CC%"=="" set "CC=clang"
if "%AR%"=="" set "AR=llvm-ar"
if "%RANLIB%"=="" set "RANLIB=llvm-ranlib"

set "ROOT=%~dp0"
set "OBJ=%ROOT%build\obj"
set "LIB=%ROOT%build\lib"
set "OUTLIB=%LIB%\libopus.a"

REM --- compile flags (baseline, applies to every file) ---
REM  OPUS_BUILD            : required, tells sources we are building the library
REM  VAR_ARRAYS            : use C99 variable length arrays for stack alloc
REM  HAVE_LRINTF           : use lrintf for faster float->int
REM  OPUS_HAVE_RTCD        : enable run-time CPU detection / dispatch
REM  CPU_INFO_BY_C         : use <cpuid.h> __get_cpuid_count in x86cpu.c
REM  OPUS_X86_MAY_HAVE_*   : compile the SIMD variants (dispatched at run time)
set CFLAGS=-O2 -DNDEBUG -DOPUS_BUILD -DVAR_ARRAYS -DHAVE_LRINTF -DOPUS_HAVE_RTCD -DCPU_INFO_BY_C -DOPUS_X86_MAY_HAVE_SSE -DOPUS_X86_MAY_HAVE_SSE2 -DOPUS_X86_MAY_HAVE_SSE4_1 -DOPUS_X86_MAY_HAVE_AVX2
set INCS=-I"%ROOT%include" -I"%ROOT%." -I"%ROOT%celt" -I"%ROOT%silk" -I"%ROOT%silk\float"

echo ============================================================
echo   CC      = %CC%
echo   AR      = %AR%
echo   OUTPUT  = %OUTLIB%
echo   SIMD    = SSE / SSE2 / SSE4.1 / AVX2 (RTCD)
echo ============================================================

where %CC% >nul 2>nul
if errorlevel 1 (
  echo [ERROR] compiler "%CC%" not found. Add llvm-mingw\bin to PATH first.
  exit /b 1
)

if not exist "%OBJ%" mkdir "%OBJ%"
if not exist "%LIB%" mkdir "%LIB%"

REM ==================== source lists (opus v1.6.1) ====================
set SRC=

REM ---- CELT (celt_sources.mk : CELT_SOURCES) ----
set SRC=%SRC% celt\bands.c celt\celt.c celt\celt_encoder.c celt\celt_decoder.c celt\cwrs.c celt\entcode.c celt\entdec.c celt\entenc.c celt\kiss_fft.c celt\laplace.c celt\mathops.c celt\mdct.c celt\modes.c celt\pitch.c celt\celt_lpc.c celt\quant_bands.c celt\rate.c celt\vq.c

REM ---- SILK base (silk_sources.mk : SILK_SOURCES) ----
set SRC=%SRC% silk\CNG.c silk\code_signs.c silk\init_decoder.c silk\decode_core.c silk\decode_frame.c silk\decode_parameters.c silk\decode_indices.c silk\decode_pulses.c silk\decoder_set_fs.c silk\dec_API.c silk\enc_API.c silk\encode_indices.c silk\encode_pulses.c silk\gain_quant.c silk\interpolate.c silk\LP_variable_cutoff.c silk\NLSF_decode.c silk\NSQ.c silk\NSQ_del_dec.c silk\PLC.c silk\shell_coder.c silk\tables_gain.c silk\tables_LTP.c silk\tables_NLSF_CB_NB_MB.c silk\tables_NLSF_CB_WB.c silk\tables_other.c silk\tables_pitch_lag.c silk\tables_pulses_per_block.c silk\VAD.c silk\control_audio_bandwidth.c silk\quant_LTP_gains.c silk\VQ_WMat_EC.c silk\HP_variable_cutoff.c silk\NLSF_encode.c silk\NLSF_VQ.c silk\NLSF_unpack.c silk\NLSF_del_dec_quant.c silk\process_NLSFs.c silk\stereo_LR_to_MS.c silk\stereo_MS_to_LR.c silk\check_control_input.c silk\control_SNR.c silk\init_encoder.c silk\control_codec.c silk\A2NLSF.c silk\ana_filt_bank_1.c silk\biquad_alt.c silk\bwexpander_32.c silk\bwexpander.c silk\debug.c silk\decode_pitch.c silk\inner_prod_aligned.c silk\lin2log.c silk\log2lin.c silk\LPC_analysis_filter.c silk\LPC_inv_pred_gain.c silk\table_LSF_cos.c silk\NLSF2A.c silk\NLSF_stabilize.c silk\NLSF_VQ_weights_laroia.c silk\pitch_est_tables.c silk\resampler.c silk\resampler_down2_3.c silk\resampler_down2.c silk\resampler_private_AR2.c silk\resampler_private_down_FIR.c silk\resampler_private_IIR_FIR.c silk\resampler_private_up2_HQ.c silk\resampler_rom.c silk\sigm_Q15.c silk\sort.c silk\sum_sqr_shift.c silk\stereo_decode_pred.c silk\stereo_encode_pred.c silk\stereo_find_predictor.c silk\stereo_quant_pred.c silk\LPC_fit.c

REM ---- SILK float (silk_sources.mk : SILK_SOURCES_FLOAT) ----
set SRC=%SRC% silk\float\apply_sine_window_FLP.c silk\float\corrMatrix_FLP.c silk\float\encode_frame_FLP.c silk\float\find_LPC_FLP.c silk\float\find_LTP_FLP.c silk\float\find_pitch_lags_FLP.c silk\float\find_pred_coefs_FLP.c silk\float\LPC_analysis_filter_FLP.c silk\float\LTP_analysis_filter_FLP.c silk\float\LTP_scale_ctrl_FLP.c silk\float\noise_shape_analysis_FLP.c silk\float\process_gains_FLP.c silk\float\regularize_correlations_FLP.c silk\float\residual_energy_FLP.c silk\float\warped_autocorrelation_FLP.c silk\float\wrappers_FLP.c silk\float\autocorrelation_FLP.c silk\float\burg_modified_FLP.c silk\float\bwexpander_FLP.c silk\float\energy_FLP.c silk\float\inner_product_FLP.c silk\float\k2a_FLP.c silk\float\LPC_inv_pred_gain_FLP.c silk\float\pitch_analysis_core_FLP.c silk\float\scale_copy_vector_FLP.c silk\float\scale_vector_FLP.c silk\float\schur_FLP.c silk\float\sort_FLP.c

REM ---- OPUS core (opus_sources.mk : OPUS_SOURCES + OPUS_SOURCES_FLOAT) ----
set SRC=%SRC% src\opus.c src\opus_decoder.c src\opus_encoder.c src\extensions.c src\opus_multistream.c src\opus_multistream_encoder.c src\opus_multistream_decoder.c src\repacketizer.c src\opus_projection_encoder.c src\opus_projection_decoder.c src\mapping_matrix.c src\analysis.c src\mlp.c src\mlp_data.c

REM ---- x86 RTCD support (CELT_SOURCES_X86_RTCD + SILK_SOURCES_X86_RTCD) ----
REM  Compiled with baseline flags; they only detect CPU / hold dispatch tables.
set SRC=%SRC% celt\x86\x86cpu.c celt\x86\x86_celt_map.c silk\x86\x86_silk_map.c

REM ---- SIMD groups: each compiled with its OWN instruction-set flags ----
set SRC_SSE=celt\x86\pitch_sse.c
set SRC_SSE2=celt\x86\pitch_sse2.c celt\x86\vq_sse2.c
set SRC_SSE41=celt\x86\celt_lpc_sse4_1.c celt\x86\pitch_sse4_1.c silk\x86\NSQ_sse4_1.c silk\x86\NSQ_del_dec_sse4_1.c silk\x86\VAD_sse4_1.c silk\x86\VQ_WMat_EC_sse4_1.c
set SRC_AVX2=celt\x86\pitch_avx.c silk\x86\NSQ_del_dec_avx2.c silk\float\x86\inner_product_FLP_avx2.c

REM ==================== compile ====================
set FAIL=0
set /a N=0

call :compile "" %SRC%
call :compile "-msse" %SRC_SSE%
call :compile "-msse2" %SRC_SSE2%
call :compile "-msse4.1" %SRC_SSE41%
call :compile "-mavx -mfma -mavx2" %SRC_AVX2%

if "%FAIL%"=="1" (
  echo.
  echo *** BUILD FAILED, see errors above ***
  exit /b 1
)

REM ==================== archive static lib ====================
if exist "%OUTLIB%" del /q "%OUTLIB%"

where %AR% >nul 2>nul
if errorlevel 1 (
  echo [ERROR] archiver "%AR%" not found on PATH.
  echo         llvm-ar.exe must be in llvm-mingw\bin. Override with: set AR=...
  exit /b 1
)

set "ALLSRC=%SRC% %SRC_SSE% %SRC_SSE2% %SRC_SSE41% %SRC_AVX2%"

echo.
echo   Archiving %N% object files into libopus.a ...
for %%f in (%ALLSRC%) do (
  set "rel=%%f"
  set "oname=!rel:\=_!"
  set "oname=!oname:.c=.o!"
  "%AR%" rc "%OUTLIB%" "%OBJ%\!oname!"
)

if not exist "%OUTLIB%" (
  echo.
  echo *** ARCHIVE FAILED: %OUTLIB% was not created ***
  echo     Check that AR="%AR%" is a working llvm-ar / ar.
  exit /b 1
)

"%RANLIB%" "%OUTLIB%"
if errorlevel 1 (
  echo.
  echo *** RANLIB FAILED ***
  exit /b 1
)

echo.
echo ============================================================
echo   BUILD OK! compiled %N% source files
echo   static lib: %OUTLIB%
echo   headers:    %ROOT%include
echo   SIMD:       SSE / SSE2 / SSE4.1 / AVX2, dispatched at run time
echo ============================================================
endlocal
exit /b 0

REM ==================== subroutine: compile one group ====================
REM  %1 = extra instruction-set flags ("" for baseline), rest = source files
:compile
set "EXTRA=%~1"
shift
:compile_loop
if "%~1"=="" goto :eof
set "rel=%~1"
set "oname=!rel:\=_!"
set "oname=!oname:.c=.o!"
echo   [CC] %rel%
"%CC%" -c %CFLAGS% %EXTRA% %INCS% "%ROOT%%rel%" -o "%OBJ%\!oname!"
if errorlevel 1 set FAIL=1
set /a N+=1
shift
goto :compile_loop
