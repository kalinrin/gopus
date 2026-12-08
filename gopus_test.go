package gopus

import (
	"math"
	"testing"
)

// TestEncodeDecodeRoundTrip encodes a 440 Hz stereo sine wave and decodes it
// back. Opus is lossy, so we only check that decoding succeeds, produces the
// expected number of samples, and yields a non-silent signal.
func TestEncodeDecodeRoundTrip(t *testing.T) {
	const (
		sampleRate = 48000
		channels   = 2
		frameSize  = 960 // 20 ms @ 48 kHz
		frames     = 50
	)

	enc, err := NewEncoder(sampleRate, channels, Audio)
	if err != nil {
		t.Fatalf("NewEncoder: %v", err)
	}
	enc.SetBitrate(64000)
	enc.SetVbr(true)

	dec, err := NewDecoder(sampleRate, channels)
	if err != nil {
		t.Fatalf("NewDecoder: %v", err)
	}

	pcm := make([]int16, frameSize*channels)
	for i := 0; i < frameSize; i++ {
		v := int16(12000 * math.Sin(2*math.Pi*440*float64(i)/sampleRate))
		pcm[channels*i] = v
		pcm[channels*i+1] = v
	}

	var energy float64
	for f := 0; f < frames; f++ {
		packet, err := enc.Encode(pcm, frameSize, 4000)
		if err != nil {
			t.Fatalf("frame %d: Encode: %v", f, err)
		}
		if len(packet) == 0 {
			t.Fatalf("frame %d: empty packet", f)
		}
		if n, err := CountFrames(packet); err != nil || n != 1 {
			t.Fatalf("frame %d: CountFrames = %d, %v; want 1, nil", f, n, err)
		}

		out, err := dec.Decode(packet, frameSize, false)
		if err != nil {
			t.Fatalf("frame %d: Decode: %v", f, err)
		}
		if len(out) != frameSize*channels {
			t.Fatalf("frame %d: decoded %d samples, want %d", f, len(out), frameSize*channels)
		}
		for _, s := range out {
			energy += float64(s) * float64(s)
		}
	}
	if energy == 0 {
		t.Fatal("decoded audio is silent")
	}
}

func TestEncoderCtl(t *testing.T) {
	enc, err := NewEncoder(48000, 1, Voip)
	if err != nil {
		t.Fatalf("NewEncoder: %v", err)
	}
	enc.SetBitrate(32000)
	if got := enc.Bitrate(); got != 32000 {
		t.Fatalf("Bitrate = %d, want 32000", got)
	}
	enc.SetApplication(Audio)
	if got := enc.Application(); got != Audio {
		t.Fatalf("Application = %d, want Audio (%d)", got, Audio)
	}
	enc.ResetState()
}

func TestInvalidArguments(t *testing.T) {
	if _, err := NewEncoder(12345, 1, Voip); err != ErrBadArgument {
		t.Fatalf("NewEncoder(bad rate) = %v, want ErrBadArgument", err)
	}
	if _, err := NewEncoder(48000, 3, Voip); err != ErrBadArgument {
		t.Fatalf("NewEncoder(bad channels) = %v, want ErrBadArgument", err)
	}
	if _, err := NewDecoder(48000, 3); err != ErrBadArgument {
		t.Fatalf("NewDecoder(bad channels) = %v, want ErrBadArgument", err)
	}

	enc, err := NewEncoder(48000, 1, Voip)
	if err != nil {
		t.Fatalf("NewEncoder: %v", err)
	}
	if _, err := enc.Encode(nil, 960, 4000); err != ErrBadArgument {
		t.Fatalf("Encode(empty pcm) = %v, want ErrBadArgument", err)
	}

	dec, err := NewDecoder(48000, 1)
	if err != nil {
		t.Fatalf("NewDecoder: %v", err)
	}
	if _, err := dec.Decode([]byte{0xff, 0xff, 0xff}, 960, false); err != ErrInvalidPacket {
		t.Fatalf("Decode(garbage) = %v, want ErrInvalidPacket", err)
	}
	if _, err := dec.Decode(nil, 0, false); err != ErrBadArgument {
		t.Fatalf("Decode(frameSize 0) = %v, want ErrBadArgument", err)
	}

	if _, err := CountFrames(nil); err != ErrBadArgument {
		t.Fatalf("CountFrames(empty) = %v, want ErrBadArgument", err)
	}
	// opus_packet_get_nb_frames only parses the packet header; it does not
	// do full validation (e.g. a 63-frame count is accepted here but
	// rejected by Decode). A code-3 TOC with the mandatory frame-count
	// byte missing is invalid even at the header level.
	if _, err := CountFrames([]byte{0x03}); err != ErrInvalidPacket {
		t.Fatalf("CountFrames(truncated) = %v, want ErrInvalidPacket", err)
	}
}
