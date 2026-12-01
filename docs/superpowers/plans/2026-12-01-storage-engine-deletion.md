# Engine deletion implementation

1. Measure each engine’s files and remove them only after confirming its download has stopped.
2. Update the reader selection before deleting the active engine.
3. Verify both confirmation flows and filesystem cleanup in tests.
