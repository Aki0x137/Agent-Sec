package audit

import (
	"context"
	"log/slog"
)

// Writer enqueues audit entries asynchronously so the request path never blocks.
type Writer struct {
	ch     chan *Entry
	logger *slog.Logger
}

// NewWriter creates a buffered async audit writer.
func NewWriter(bufferSize int, logger *slog.Logger) *Writer {
	if bufferSize <= 0 {
		bufferSize = 1024
	}
	if logger == nil {
		logger = slog.Default()
	}
	return &Writer{
		ch:     make(chan *Entry, bufferSize),
		logger: logger,
	}
}

// Enqueue adds an entry to the async write path. Drops with a log if the buffer is full.
func (w *Writer) Enqueue(entry *Entry) {
	select {
	case w.ch <- entry:
	default:
		w.logger.Error("audit buffer full; dropping entry",
			"event_type", entry.EventType,
			"agent_id", entry.ResourceID,
		)
	}
}

// Run drains the channel until the ctx is cancelled. Persistence is wired in Phase 1.
func (w *Writer) Run(ctx context.Context) {
	for {
		select {
		case <-ctx.Done():
			return
		case entry := <-w.ch:
			w.logger.Info("audit entry enqueued for persistence",
				"event_type", entry.EventType,
				"agent_id", entry.ResourceID,
			)
		}
	}
}
