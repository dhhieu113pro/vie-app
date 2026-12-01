# Document audio progress

The library, reader, and player show how many document sections have finished generating. Once all sections have audio they show “Fully generated”. The calculation follows the current engine and voice, uses validated cached audio when reopening documents, and excludes audio still in progress.
