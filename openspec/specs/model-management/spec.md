# model-management Specification

## Purpose

Defines the Whisper model catalog and its files: sizes and RAM needs, where each engine stores models and how the app decides one is downloaded, downloading, cancelling and deleting, the AI Models screen, and how the selected model is kept valid.

## Requirements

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

### Requirement: whisper.cpp model files
whisper.cpp models SHALL be single files in `~/Library/Application Support/SpeakType/whispercpp/`: `ggml-large-v3-turbo.bin`, `ggml-medium.bin`, `ggml-small.en.bin`, `ggml-base.en.bin` and `ggml-tiny.bin` for the 5 models in catalog order. Each SHALL be downloaded from `https://huggingface.co/ggerganov/whisper.cpp/resolve/main/<file name>`.

#### Scenario: Where Whisper Base lives
- **WHEN** Whisper Base is downloaded for whisper.cpp
- **THEN** it is stored as `whispercpp/ggml-base.en.bin`

### Requirement: whisper.cpp model presence
A whisper.cpp model SHALL count as downloaded when its file exists and is at least 80% of its expected size: 1,500,000,000 bytes for Large v3 Turbo, 1,400,000,000 for Medium, 460,000,000 for Small, 140,000,000 for Base and 74,000,000 for Tiny.

#### Scenario: Truncated file
- **WHEN** `ggml-tiny.bin` is 50,000,000 bytes
- **THEN** Whisper Tiny counts as not downloaded

### Requirement: whisper.cpp download progress and resume
A whisper.cpp download SHALL write into `<file name>.partial` and report progress from 0 to 1. When a `.partial` file already exists, the download SHALL resume with a `Range: bytes=<size>-` request. If the server answers 200 instead of 206, the app SHALL discard the partial bytes and write the whole file again. A second download of a model already downloading SHALL be ignored.

#### Scenario: Interrupted download resumes
- **WHEN** a download stopped after 300 MB and the user downloads the model again
- **THEN** the request asks for the bytes from 300 MB onwards and appends them

### Requirement: whisper.cpp download completion
Any HTTP status other than 200 or 206 SHALL fail the download with "Model download failed with HTTP <code>". A finished download smaller than 80% of the expected size SHALL fail with "Model download incomplete: expected <n> bytes, got <m>", where n is that 80% figure, and stay a `.partial` file. A complete download SHALL replace any existing model file.

#### Scenario: Not found
- **WHEN** the server returns 404
- **THEN** the model row shows "Model download failed with HTTP 404"

### Requirement: WhisperKit model folders
WhisperKit models SHALL be stored in `~/Library/Application Support/SpeakType/huggingface/models/argmaxinc/whisperkit-coreml/<variant>/` and downloaded with WhisperKit's own downloader. The list of downloaded WhisperKit models SHALL be built in the background the first time WhisperKit's catalog is used, and not before.

#### Scenario: whisper.cpp user
- **WHEN** whisper.cpp is selected and the user never opens WhisperKit
- **THEN** the app never scans the WhisperKit models folder

### Requirement: WhisperKit model presence
A WhisperKit folder SHALL count as a downloaded model only when its name is a catalog variant, it contains `config.json` and at least one `.mlmodelc` item, and its total size is at least 80% of the expected size: 1,400,000,000 bytes for Large v3 Turbo, 1,300,000,000 for Medium, 200,000,000 for Small, 70,000,000 for Base and 30,000,000 for Tiny.

#### Scenario: Folder without config
- **WHEN** a model folder has `.mlmodelc` items but no `config.json`
- **THEN** the model counts as not downloaded

#### Scenario: Unknown folder
- **WHEN** the models folder contains `openai_whisper-large-v2` with all its files
- **THEN** it is ignored

### Requirement: WhisperKit duplicate-model retry
If a WhisperKit download fails with an error containing "Multiple models found", the app SHALL show "Cleaning duplicates...", delete the model folder, wait 2 seconds, show "Retrying download..." and try once more. If the retry fails it SHALL show "Error: <message>" followed by "Try deleting the model and downloading it again."

#### Scenario: Duplicate models in the cache
- **WHEN** the first download fails with "Multiple models found"
- **THEN** the app deletes the folder and retries the download once

### Requirement: WhisperKit download errors
Any other WhisperKit download failure SHALL reset the model's progress to 0 and show the error followed by "(Try Trash icon to clean cache)".

#### Scenario: Network down
- **WHEN** a WhisperKit download fails because the network is down
- **THEN** the row shows the network error and "(Try Trash icon to clean cache)"

### Requirement: Legacy model folder migration
When WhisperKit's catalog is first used, if `~/Documents/huggingface` exists and `~/Library/Application Support/SpeakType/huggingface` does not, the app SHALL move the former to the latter. A failed move SHALL be logged and the app SHALL carry on without the old models.

#### Scenario: Upgrading from upstream
- **WHEN** models exist only under `~/Documents/huggingface` and WhisperKit's catalog is used
- **THEN** they are moved to Application Support and count as downloaded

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

### Requirement: AI Models screen
The AI Models screen SHALL show "Checking downloaded models…" until the selected engine's model list is ready. It SHALL then show the recommended model for the Mac's RAM, the selected model under "Default Model" (or "No model selected"), and a row per catalog model under "Available Models". When no model is downloaded it SHALL show "Download a Model to Get Started".

#### Scenario: Nothing downloaded
- **WHEN** no model is downloaded for the selected engine
- **THEN** the screen shows "Download a Model to Get Started" and "No model selected"

### Requirement: Model rows
Each model row SHALL show the name, "Multilingual" or "English-only", the size, speed and accuracy scores, any RAM warning and any error. It SHALL offer "Download" when the model is not downloaded, and "Cancel" with a percentage and a progress bar while downloading. It SHALL show "Selected" for the selected model, and a delete button for every downloaded model, including the selected one.

#### Scenario: Downloading
- **WHEN** Whisper Base is 40% downloaded
- **THEN** its row shows "40%", a progress bar and "Cancel"

### Requirement: Using a model
A downloaded model that is not selected SHALL offer "Use". "Use" SHALL load the model and select it only if the load succeeds. While loading, the button SHALL show the load stage, the seconds elapsed after 15 seconds, and "Taking longer than expected…" after 30 seconds. A failed load SHALL show the error in the row.

#### Scenario: Using another model
- **WHEN** the user clicks "Use" on downloaded Whisper Base and it loads
- **THEN** Whisper Base becomes the selected model

#### Scenario: Load fails
- **WHEN** the user clicks "Use" and the load fails
- **THEN** the selection does not change and the row shows the error

### Requirement: Selection is kept valid
When the AI Models screen loads, and after each delete, the selected model SHALL be kept if it is still downloaded for the selected engine. Otherwise the first downloaded model in catalog order SHALL be selected, or the selection SHALL be cleared when none is downloaded.

#### Scenario: Selected model deleted
- **WHEN** the selected Whisper Small is deleted and Whisper Tiny is downloaded
- **THEN** Whisper Tiny becomes the selected model

### Requirement: First-run prompt to download
When the main window first appears and no model is downloaded for the selected engine, the app SHALL open the AI Models screen, once per install, recorded by the UserDefaults key `hasShownModelPrompt`.

#### Scenario: Fresh install
- **WHEN** the user finishes onboarding with no models downloaded
- **THEN** the main window opens on AI Models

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
