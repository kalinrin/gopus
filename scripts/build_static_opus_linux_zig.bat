@echo off
setlocal EnableDelayedExpansion

REM ============================================================
REM  Opus 1.6.1 static library builder for LINUX x64, cross-
REM  compiled ON WINDOWS with zig cc (bundled clang + glibc
REM  headers, no WSL / VM needed).
REM  Output: build\lib-linux\libopus.a  (ELF, float / generic C)
REM
REM  Usage:
REM    1) Install zig (https://ziglang.org/download/) and add it to PATH
REM    2) git checkout v1.6.1   (must match the Windows library version;
REM       the hardcoded source list below is the 1.6.1 list)
REM    3) Run:  build_static_opus_linux_zig.bat
REM
REM  Then copy build\lib-linux\libopus.a to
REM  gopus\opus\lib\linux_amd64\libopus.a
REM
REM  -fPIC: needed so the .a links into PIE executables on Linux.
REM  gnu.2.17: build against old glibc headers for maximum
REM  compatibility (the .a itself only references libc symbols
REM  that are resolved when the end user links their program).
REM ============================================================

set "ZIGCC=zig cc -target x86_64-linux-gnu.2.17"
set "AR=zig ar"
set "RANLIB=zig ranlib"

set "ROOT=%~dp0"
set "OBJ=%ROOT%build\obj-linux"
set "LIB=%ROOT%build\lib-linux"
set "OUTLIB=%LIB%\libopus.a"

set CFLAGS=-O2 -DNDEBUG -DOPUS_BUILD -DVAR_ARRAYS -DHAVE_LRINTF -fPIC
set INCS=-I"%ROOT%include" -I"%ROOT%." -I"%ROOT%celt" -I"%ROOT%silk" -I"%ROOT%silk\float"

echo ============================================================
echo   CC      = %ZIGCC%
echo   AR      = %AR%
echo   OUTPUT  = %OUTLIB%
echo ============================================================

where zig >nul 2>nul
if errorlevel 1 (
  echo [ERROR] zig not found on PATH. Install zig and retry.
  exit /b 1
)

if not exist "%OBJ%" mkdir "%OBJ%"
if not exist "%LIB%" mkdir "%LIB%"

REM ==================== source list (opus v1.6.1) ====================
set SRC=

REM ---- CELT (celt_sources.mk : CELT_SOURCES) ----
set SRC=%SRC% celt\bands.c celt\celt.c celt\celt_encoder.c celt\celt_decoder.c celt\cwrs.c celt\entcode.c celt\entdec.c celt\entenc.c celt\kiss_fft.c celt\laplace.c celt\mathops.c celt\mdct.c celt\modes.c celt\pitch.c celt\celt_lpc.c celt\quant_bands.c celt\rate.c celt\vq.c

REM ---- SILK base (silk_sources.mk : SILK_SOURCES) ----
set SRC=%SRC% silk\CNG.c silk\code_signs.c silk\init_decoder.c silk\decode_core.c silk\decode_frame.c silk\decode_parameters.c silk\decode_indices.c silk\decode_pulses.c silk\decoder_set_fs.c silk\dec_API.c silk\enc_API.c silk\encode_indices.c silk\encode_pulses.c silk\gain_quant.c silk\interpolate.c silk\LP_variable_cutoff.c silk\NLSF_decode.c silk\NSQ.c silk\NSQ_del_dec.c silk\PLC.c silk\shell_coder.c silk\tables_gain.c silk\tables_LTP.c silk\tables_NLSF_CB_NB_MB.c silk\tables_NLSF_CB_WB.c silk\tables_other.c silk\tables_pitch_lag.c silk\tables_pulses_per_block.c silk\VAD.c silk\control_audio_bandwidth.c silk\quant_LTP_gains.c silk\VQ_WMat_EC.c silk\HP_variable_cutoff.c silk\NLSF_encode.c silk\NLSF_VQ.c silk\NLSF_unpack.c silk\NLSF_del_dec_quant.c silk\process_NLSFs.c silk\stereo_LR_to_MS.c silk\stereo_MS_to_LR.c silk\check_control_input.c silk\control_SNR.c silk\init_encoder.c silk\control_codec.c silk\A2NLSF.c silk\ana_filt_bank_1.c silk\biquad_alt.c silk\bwexpander_32.c silk\bwexpander.c silk\debug.c silk\decode_pitch.c silk\inner_prod_aligned.c silk\lin2log.c silk\log2lin.c silk\LPC_analysis_filter.c silk\LPC_inv_pred_gain.c silk\table_LSF_cos.c silk\NLSF2A.c silk\NLSF_stabilize.c silk\NLSF_VQ_weights_laroia.c silk\pitch_est_tables.c silk\resampler.c silk\resampler_down2_3.c silk\resampler_down2.c silk\resampler_private_AR2.c silk\resampler_private_down_FIR.c silk\resampler_private_IIR_FIR.c silk\resampler_private_up2_HQ.c silk\resampler_rom.c silk\sigm_Q15.c silk\sort.c silk\sum_sqr_shift.c silk\stereo_decode_pred.c silk\stereo_encode_pred.c silk\stereo_find_predictor.c silk\stereo_quant_pred.c silk\LPC_fit.c

REM ---- SILK float (silk_sources.mk : SILK_SOURCES_FLOAT) ----
set SRC=%SRC% silk\float\apply_sine_window_FLP.c silk\float\corrMatrix_FLP.c silk\float\encode_frame_FLP.c silk\float\find_LPC_FLP.c silk\float\find_LTP_FLP.c silk\float\find_pitch_lags_FLP.c silk\float\find_pred_coefs_FLP.c silk\float\LPC_analysis_filter_FLP.c silk\float\LTP_analysis_filter_FLP.c silk\float\LTP_scale_ctrl_FLP.c silk\float\noise_shape_analysis_FLP.c silk\float\process_gains_FLP.c silk\float\regularize_correlations_FLP.c silk\float\residual_energy_FLP.c silk\float\warped_autocorrelation_FLP.c silk\float\wrappers_FLP.c silk\float\autocorrelation_FLP.c silk\float\burg_modified_FLP.c silk\float\bwexpander_FLP.c silk\float\energy_FLP.c silk\float\inner_product_FLP.c silk\float\k2a_FLP.c silk\float\LPC_inv_pred_gain_FLP.c silk\float\pitch_analysis_core_FLP.c silk\float\scale_copy_vector_FLP.c silk\float\scale_vector_FLP.c silk\float\schur_FLP.c silk\float\sort_FLP.c

REM ---- OPUS core (opus_sources.mk : OPUS_SOURCES + OPUS_SOURCES_FLOAT) ----
set SRC=%SRC% src\opus.c src\opus_decoder.c src\opus_encoder.c src\extensions.c src\opus_multistream.c src\opus_multistream_encoder.c src\opus_multistream_decoder.c src\repacketizer.c src\opus_projection_encoder.c src\opus_projection_decoder.c src\mapping_matrix.c src\analysis.c src\mlp.c src\mlp_data.c

REM ==================== compile ====================
set FAIL=0
set /a N=0
for %%f in (%SRC%) do (
  set /a N+=1
  set "rel=%%f"
  set "oname=!rel:\=_!"
  set "oname=!oname:.c=.o!"
  echo   [CC] %%f
  %ZIGCC% -c %CFLAGS% %INCS% "%ROOT%%%f" -o "%OBJ%\!oname!"
  if errorlevel 1 set FAIL=1
)

if "%FAIL%"=="1" (
  echo.
  echo *** BUILD FAILED, see errors above ***
  exit /b 1
)

REM ==================== archive static lib ====================
if exist "%OUTLIB%" del /q "%OUTLIB%"

echo.
echo   Archiving %N% object files into libopus.a ...
for %%f in (%SRC%) do (
  set "rel=%%f"
  set "oname=!rel:\=_!"
  set "oname=!oname:.c=.o!"
  %AR% rc "%OUTLIB%" "%OBJ%\!oname!"
  if errorlevel 1 (
    echo *** AR FAILED on !oname! ***
    exit /b 1
  )
)

if not exist "%OUTLIB%" (
  echo.
  echo *** ARCHIVE FAILED: %OUTLIB% was not created ***
  exit /b 1
)

%RANLIB% "%OUTLIB%"

echo.
echo ============================================================
echo   BUILD OK! compiled %N% source files for Linux x64
echo   static lib: %OUTLIB%
echo.
echo   Copy it to gopus\opus\lib\linux_amd64\libopus.a
echo ============================================================
endlocal
