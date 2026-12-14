## MODIFIED Requirements

### Requirement: Model catalog
The whisper.cpp and WhisperKit engines SHALL offer these 5 models, in this order, each identified by its variant:

| Name | Variant |
| --- | --- |
| Whisper Large v3 Turbo | `openai_whisper-large-v3_turbo` |
| Whisper Medium | `openai_whisper-medium` |
| Whisper Small | `openai_whisper-small.en` |
| Whisper Base | `openai_whisper-base.en` |
| Whisper Tiny | `openai_whisper-tiny` |

Variants ending in `.en` SHALL be shown as "English-only", the rest as "Multilingual".

#### Scenario: Catalog order
- **WHEN** the AI Models screen lists the models under whisper.cpp
- **THEN** Whisper Large v3 Turbo is first and Whisper Tiny is last

### Requirement: Download sizes shown
The size shown for a model SHALL be the download size for the selected engine:

| Model | whisper.cpp | WhisperKit | Parakeet |
| --- | --- | --- | --- |
| Whisper Large v3 Turbo | 1.6 GB | 1.6 GB | — |
| Whisper Medium | 1.5 GB | 1.5 GB | — |
| Whisper Small | 488 MB | 244 MB | — |
| Whisper Base | 148 MB | 74 MB | — |
| Whisper Tiny | 78 MB | 39 MB | — |
| Parakeet TDT v2 | — | — | 443 MB |

#### Scenario: Size follows the engine
- **WHEN** whisper.cpp is selected
- **THEN** Whisper Small is listed as 488 MB

### Requirement: Recommendation and RAM warning
The minimum RAM SHALL be 8 GB for Large v3 Turbo and Medium, 4 GB for Small and Parakeet TDT v2, and 2 GB for Base and Tiny. The recommended model SHALL be the first model in the selected engine's catalog whose minimum RAM is at most the Mac's RAM in whole gigabytes, or the last model in that catalog when none fits. A model whose minimum RAM is above the Mac's RAM SHALL show "Requires <n>GB+ RAM — your Mac has <m>GB". The warning SHALL NOT stop the user downloading or using it.

#### Scenario: 8 GB Mac
- **WHEN** the Mac has 8 GB of RAM and whisper.cpp is selected
- **THEN** Whisper Large v3 Turbo is recommended and no model shows a RAM warning

#### Scenario: 4 GB Mac
- **WHEN** the Mac has 4 GB of RAM and whisper.cpp is selected
- **THEN** Whisper Small is recommended and the two 8 GB models show "Requires 8GB+ RAM — your Mac has 4GB"

#### Scenario: Parakeet selected
- **WHEN** Parakeet is the selected engine
- **THEN** Parakeet TDT v2 is the recommended model

### Requirement: Presence follows the selected engine
Whether a model is downloaded SHALL always be judged for the selected engine: by the whisper.cpp file check when whisper.cpp is selected, by the Parakeet presence check when Parakeet is selected, and by the WhisperKit model list otherwise. A model that is not in the selected engine's catalog SHALL never count as downloaded, and neither SHALL an empty variant.

#### Scenario: Only a whisper.cpp model on disk
- **WHEN** `ggml-large-v3-turbo.bin` is complete, no CoreML models exist and whisper.cpp is selected
- **THEN** Whisper Large v3 Turbo counts as downloaded

#### Scenario: Parakeet model under a Whisper engine
- **WHEN** the Parakeet model is downloaded and whisper.cpp is selected
- **THEN** `parakeet-tdt-0.6b-v2` does not count as downloaded

### Requirement: Cancelling a download
Cancelling a download SHALL stop it, reset its progress to 0, and delete the model's files: for whisper.cpp both the model file and its `.partial` file, for WhisperKit the model's folder, and for Parakeet the model's folder. A cancelled download SHALL NOT be reported as an error.

#### Scenario: Cancel a whisper.cpp download
- **WHEN** the user cancels a whisper.cpp download half-way
- **THEN** no `.partial` file remains and the row shows "Download" with no error

### Requirement: Deleting a model
Deleting a model SHALL ask "Delete <name>?" with "This removes the downloaded model files from this Mac." and the buttons "Delete Model" and "Cancel". Confirming SHALL remove the model's files for the selected engine. Deleting a WhisperKit model SHALL remove only that variant's folder, and SHALL do nothing for a variant not in the catalog. Deleting the Parakeet model SHALL remove its folder.

#### Scenario: Delete a model
- **WHEN** the user confirms deleting Whisper Tiny under whisper.cpp
- **THEN** `ggml-tiny.bin` is removed and the row shows "Download"

## ADDED Requirements

### Requirement: Parakeet model files
The Parakeet model SHALL be stored in its own folder under `~/Library/Application Support/SpeakType/parakeet/`, downloaded through the FluidAudio package from its Hugging Face repository. No other engine's files SHALL be read from or written to that folder.

#### Scenario: Download location
- **WHEN** the user downloads Parakeet TDT v2
- **THEN** its files are written under `~/Library/Application Support/SpeakType/parakeet/`

### Requirement: Parakeet model presence
The Parakeet model SHALL count as downloaded only when FluidAudio's completeness check passes for its folder and the file `.prepared` exists in that folder.

#### Scenario: Interrupted before preparation finished
- **WHEN** every model file is present but `.prepared` is missing
- **THEN** the row shows "Download"

### Requirement: Parakeet catalog
The Parakeet engine SHALL offer exactly one model, Parakeet TDT v2, with the variant `parakeet-tdt-0.6b-v2`, shown as "English-only".

#### Scenario: Parakeet catalog
- **WHEN** Parakeet is the selected engine
- **THEN** the AI Models screen lists only Parakeet TDT v2, marked "English-only"

### Requirement: Catalog follows the selected engine
Screens that list models to choose from SHALL list the selected engine's catalog. A model's name SHALL be resolvable from its variant whichever engine is selected.

#### Scenario: History made with another engine
- **WHEN** whisper.cpp is selected and a history entry was transcribed with `parakeet-tdt-0.6b-v2`
- **THEN** the entry shows the model name "Parakeet TDT v2"

### Requirement: Download stage label
While a model downloads, its row SHALL label the progress "Downloading <variant>", or the engine's stage label when the engine reports one.

#### Scenario: Parakeet being prepared
- **WHEN** part of the Parakeet model is being compiled
- **THEN** its row shows "Preparing model for this Mac…" with the progress bar and "Cancel"

### Requirement: Parakeet download and preparation
Downloading the Parakeet model SHALL fetch its files, then load the model once from disk so that CoreML has compiled it for this Mac, and only then write `.prepared` and report it as downloaded. A later download SHALL wait for a cancelled one to stop before writing to the folder. Pressing "Download" again SHALL reuse files that are already complete.

#### Scenario: Successful download
- **WHEN** the user downloads Parakeet TDT v2 and both steps succeed
- **THEN** the row offers "Use" and the first dictation does not wait for a compile

### Requirement: Parakeet download progress and failures
Progress SHALL run from 0 to 90% while the Parakeet files are fetched and compiled, SHALL never move backwards, and SHALL stay at or below 90% until the final load finishes. The stage label "Preparing model for this Mac…" SHALL show from the first compile until the download ends. A failure in either step SHALL show the error in the row and leave the model not downloaded.

#### Scenario: Preparation fails
- **WHEN** the files download but loading the model fails
- **THEN** the row shows the error and "Download"
