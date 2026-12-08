//go:build cgo && (windows || linux) && amd64

package gopus

// Link against the prebuilt static Opus library (opus 1.6.1).
//
// Layout expected inside this module:
//   gopus/opus/include/opus.h , opus_defines.h , opus_types.h , ...
//   gopus/opus/lib/windows_amd64/libopus.a   (llvm-mingw clang, COFF)
//   gopus/opus/lib/linux_amd64/libopus.a     (gcc/clang, ELF)
//
// ${SRCDIR} expands to the directory of this source file, so the paths
// stay valid no matter where the module is checked out. The #cgo lines
// below are filtered by GOOS, so each platform links its own archive.

/*
#cgo CFLAGS: -I${SRCDIR}/opus/include
#cgo windows LDFLAGS: -L${SRCDIR}/opus/lib/windows_amd64 -lopus -lm
#cgo linux LDFLAGS: -L${SRCDIR}/opus/lib/linux_amd64 -lopus -lm

#include <opus.h>

enum {
  gopus_ok = OPUS_OK,
  gopus_bad_arg = OPUS_BAD_ARG,
  gopus_small_buffer = OPUS_BUFFER_TOO_SMALL,
  gopus_internal = OPUS_INTERNAL_ERROR,
  gopus_invalid_packet = OPUS_INVALID_PACKET,
  gopus_unimplemented = OPUS_UNIMPLEMENTED,
  gopus_invalid_state = OPUS_INVALID_STATE,
  gopus_alloc_fail = OPUS_ALLOC_FAIL,
};

enum {
  gopus_application_voip    = OPUS_APPLICATION_VOIP,
  gopus_application_audio   = OPUS_APPLICATION_AUDIO,
  gopus_restricted_lowdelay = OPUS_APPLICATION_RESTRICTED_LOWDELAY,
  gopus_bitrate_max         = OPUS_BITRATE_MAX,
};

void gopus_setvbr(OpusEncoder *encoder, int vbr) {
  opus_encoder_ctl(encoder, OPUS_SET_VBR(vbr));
}

void gopus_setbitrate(OpusEncoder *encoder, int bitrate) {
  opus_encoder_ctl(encoder, OPUS_SET_BITRATE(bitrate));
}

opus_int32 gopus_bitrate(OpusEncoder *encoder) {
  opus_int32 bitrate;
  opus_encoder_ctl(encoder, OPUS_GET_BITRATE(&bitrate));
  return bitrate;
}

void gopus_setapplication(OpusEncoder *encoder, int application) {
  opus_encoder_ctl(encoder, OPUS_SET_APPLICATION(application));
}

opus_int32 gopus_application(OpusEncoder *encoder) {
  opus_int32 application;
  opus_encoder_ctl(encoder, OPUS_GET_APPLICATION(&application));
  return application;
}

void gopus_encoder_resetstate(OpusEncoder *encoder) {
  opus_encoder_ctl(encoder, OPUS_RESET_STATE);
}

void gopus_decoder_resetstate(OpusDecoder *decoder) {
  opus_decoder_ctl(decoder, OPUS_RESET_STATE);
}
*/
import "C"

import (
	"errors"
	"unsafe"
)

type Application int

const (
	Voip               Application = C.gopus_application_voip
	Audio              Application = C.gopus_application_audio
	RestrictedLowDelay Application = C.gopus_restricted_lowdelay
)

const (
	BitrateMaximum = C.gopus_bitrate_max
)

type Encoder struct {
	data     []byte
	cEncoder *C.struct_OpusEncoder
}

func NewEncoder(sampleRate, channels int, application Application) (*Encoder, error) {
	// opus_encoder_get_size returns 0 for invalid channel counts;
	// bail out before allocating, or &data[0] below would panic.
	size := int(C.opus_encoder_get_size(C.int(channels)))
	if size <= 0 {
		return nil, ErrBadArgument
	}
	encoder := &Encoder{}
	encoder.data = make([]byte, size)
	encoder.cEncoder = (*C.struct_OpusEncoder)(unsafe.Pointer(&encoder.data[0]))

	ret := C.opus_encoder_init(encoder.cEncoder, C.opus_int32(sampleRate), C.int(channels), C.int(application))
	if err := getErr(ret); err != nil {
		return nil, err
	}
	return encoder, nil
}

func (e *Encoder) Encode(pcm []int16, frameSize, maxDataBytes int) ([]byte, error) {
	if len(pcm) == 0 || maxDataBytes <= 0 {
		return nil, ErrBadArgument
	}
	pcmPtr := (*C.opus_int16)(unsafe.Pointer(&pcm[0]))

	data := make([]byte, maxDataBytes)
	dataPtr := (*C.uchar)(unsafe.Pointer(&data[0]))

	encodedC := C.opus_encode(e.cEncoder, pcmPtr, C.int(frameSize), dataPtr, C.opus_int32(len(data)))
	encoded := int(encodedC)

	if encoded < 0 {
		return nil, getErr(C.int(encodedC))
	}
	return data[0:encoded], nil
}

func (e *Encoder) SetVbr(vbr bool) {
	var cVbr C.int
	if vbr {
		cVbr = 1
	} else {
		cVbr = 0
	}
	C.gopus_setvbr(e.cEncoder, cVbr)
}

func (e *Encoder) SetBitrate(bitrate int) {
	C.gopus_setbitrate(e.cEncoder, C.int(bitrate))
}

func (e *Encoder) Bitrate() int {
	return int(C.gopus_bitrate(e.cEncoder))
}

func (e *Encoder) SetApplication(application Application) {
	C.gopus_setapplication(e.cEncoder, C.int(application))
}

func (e *Encoder) Application() Application {
	return Application(C.gopus_application(e.cEncoder))
}

func (e *Encoder) ResetState() {
	C.gopus_encoder_resetstate(e.cEncoder)
}

type Decoder struct {
	data     []byte
	cDecoder *C.struct_OpusDecoder
	channels int
}

func NewDecoder(sampleRate, channels int) (*Decoder, error) {
	// opus_decoder_get_size returns 0 for invalid channel counts;
	// bail out before allocating, or &data[0] below would panic.
	size := int(C.opus_decoder_get_size(C.int(channels)))
	if size <= 0 {
		return nil, ErrBadArgument
	}
	decoder := &Decoder{}
	decoder.data = make([]byte, size)
	decoder.cDecoder = (*C.struct_OpusDecoder)(unsafe.Pointer(&decoder.data[0]))

	ret := C.opus_decoder_init(decoder.cDecoder, C.opus_int32(sampleRate), C.int(channels))
	if err := getErr(ret); err != nil {
		return nil, err
	}
	decoder.channels = channels

	return decoder, nil
}

func (d *Decoder) Decode(data []byte, frameSize int, fec bool) ([]int16, error) {
	if frameSize <= 0 {
		return nil, ErrBadArgument
	}
	var dataPtr *C.uchar
	if len(data) > 0 {
		dataPtr = (*C.uchar)(unsafe.Pointer(&data[0]))
	}
	dataLen := C.opus_int32(len(data))

	output := make([]int16, d.channels*frameSize)
	outputPtr := (*C.opus_int16)(unsafe.Pointer(&output[0]))

	var cFec C.int
	if fec {
		cFec = 1
	} else {
		cFec = 0
	}

	cRet := C.opus_decode(d.cDecoder, dataPtr, dataLen, outputPtr, C.int(frameSize), cFec)
	ret := int(cRet)

	if ret < 0 {
		return nil, getErr(cRet)
	}
	return output[:ret*d.channels], nil
}

func (d *Decoder) ResetState() {
	C.gopus_decoder_resetstate(d.cDecoder)
}

func CountFrames(data []byte) (int, error) {
	var dataPtr *C.uchar
	if len(data) > 0 {
		dataPtr = (*C.uchar)(unsafe.Pointer(&data[0]))
	}
	cLen := C.opus_int32(len(data))

	// On success opus_packet_get_nb_frames returns a positive frame
	// count, not OPUS_OK; only negative values are error codes.
	cRet := C.opus_packet_get_nb_frames(dataPtr, cLen)
	if cRet < 0 {
		return 0, getErr(cRet)
	}
	return int(cRet), nil
}

var (
	ErrBadArgument   = errors.New("bad argument")
	ErrSmallBuffer   = errors.New("buffer is too small")
	ErrInternal      = errors.New("internal error")
	ErrInvalidPacket = errors.New("invalid packet")
	ErrUnimplemented = errors.New("unimplemented")
	ErrInvalidState  = errors.New("invalid state")
	ErrAllocFail     = errors.New("allocation failed")
	ErrUnknown       = errors.New("unknown error")
)

func getErr(code C.int) error {
	switch code {
	case C.gopus_ok:
		return nil
	case C.gopus_bad_arg:
		return ErrBadArgument
	case C.gopus_small_buffer:
		return ErrSmallBuffer
	case C.gopus_internal:
		return ErrInternal
	case C.gopus_invalid_packet:
		return ErrInvalidPacket
	case C.gopus_unimplemented:
		return ErrUnimplemented
	case C.gopus_invalid_state:
		return ErrInvalidState
	case C.gopus_alloc_fail:
		return ErrAllocFail
	default:
		return ErrUnknown
	}
}
