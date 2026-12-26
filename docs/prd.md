# Product requirements: Collage

## Problem and user
A person who posts travel, event and family photos builds collages by hand: pick a frame, drop photos in, crop each one so the face and the place both show, and repeat to combine several collages into one post. They want creative frames with thin white inline borders, and an automatic mode that does the sorting and cropping.

## Requirements

| ID | Requirement |
|---|---|
| FR-1 | Import many photos at once from Photos and from Files (iCloud Drive included): HEIC, JPEG, PNG, RAW. One bad file never stops the others. |
| FR-2 | At least 80 frames for 1 to 11 photos: grid, slanted, curved, creative (hearts, puzzles, arches, zigzags, rays) and shapes. The frames in the user's samples are all present. Random makes new frames that are not in the list. |
| FR-3 | Canvas sizes for popular social posts, and a custom size. |
| FR-4 | Inline borders between photos, white by default, none around the edge. Width, color, outer border, corner radius and background can be changed. |
| FR-5 | A cell can hold another collage, so several collages make one larger collage. |
| FR-6 | Auto collage: chooses frames, cells and crops so that faces and bodies are whole and the background still shows. |
| FR-7 | Smart sorting: the user may pick any photos. Photos that do not match are set aside with a reason, moved to another collage of the same larger collage, or put in a separate collage. The user can overrule each decision. |
| FR-8 | One color scheme for the photos: off, per collage, or the same for all collages. Borders are not changed by it. |
| FR-9 | Edit: pan, zoom, swap, replace, frame, size, style, undo and redo. Projects are saved. |
| FR-10 | Export at 1x or 2x, JPEG or PNG, to Photos, Files or the share sheet. |
| FR-11 | Whole gallery: look through the photo library, make collages for each day or trip, and save the ones the user keeps. |
| NFR-1 | Everything runs on the device, with no network. |
| NFR-2 | iOS 26, iPhone and iPad, portrait and landscape, VoiceOver. |

## Out of scope
Stickers, text, video, templates from a server, accounts, cloud AI.
