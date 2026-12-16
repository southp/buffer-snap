# Spike: what does Buffer accept in an idea with media?

Tested for [#158](https://github.com/southp/buffer-snap/issues/158) on 2026-12-16, against Buffer's live API with an API
key from a test account whose limits are 3 channels and 100 ideas. The samples were generated, with a made-up location.
What needs an iPhone is in [#170](https://github.com/southp/buffer-snap/issues/170).

## Bottom line

- **Pictures, GIFs and videos work in one idea**, in any mix tried, with or without text.
- **Buffer keeps the location in pictures and videos**, and serves each file at a URL that opens without signing in.
  BufSnap has to remove it before uploading.
- **Nothing enforced a limit on attachments**, up to 30. BufSnap keeps its own limit of 10, the number Buffer reportedly
  documents, as Buffer could start enforcing it and refuse ideas that go past it.

## Answers

| Question | Answer |
|---|---|
| How many attachments can an idea take? | 10, 11 and 30 were all saved, so there's no error past a limit to handle. The one with 11 also opens, edits and saves in Buffer Create. Buffer's help center reportedly says 10 |
| Pictures and video together? | ✅ A HEIC and a `.mov` |
| Several videos, or a GIF with them? | ✅ Two videos and a GIF |
| Media with no text? | ✅ With `text` left out |
| iPhone-style video (HEVC, AAC, `.mov`)? | ✅ Uploads, and is stored as it is: still HEVC, not converted. It plays in Buffer Create |
| Attached right after the upload? | ✅ Every upload came back `ready`, and worked at once |
| On the Free plan? | Uploads work on this account, which has the `uploads` entitlement. The API doesn't name the plan |
| Does location survive? | 🔴 **Yes**, in a JPEG, a HEIC and a `.mov`. The phone's model survives too |

## What Buffer does with a file

| Sent | Stored as | Location |
|---|---|---|
| JPEG | The same bytes | Kept |
| HEIC | JPEG, same pixels | **Kept, through the conversion** |
| GIF | GIF | None in the sample |
| HEVC `.mov` | The same format | Kept |
| H.264 `.mp4` | The same format | None in the sample |

The asset's `source` is a file on `buffer-media-uploads.s3.amazonaws.com`. Anyone with the link can open it.

## Failures

| What was sent | Answer |
|---|---|
| A bad key | `401`, `{"error":"unauthorized"}` |
| Another organization's ID | `403`, plain text, **no** `WWW-Authenticate`. The guide says a missing scope names itself there, so the two can be told apart |
| A format Buffer doesn't take (`.dng`) | `415`, plain text with the list of formats |
| A PNG named `.mov` | `201`, stored as a video. The name decides, so the app has to send the right extension |
| A 10.8 MB PNG | `201`, though the documented limit is 10 MB. Don't rely on it |
| `createIdea` with an asset ID that doesn't exist | `InvalidInputError`: "Asset … not found." |
| `createIdea` with a video sent as `image` | `InvalidInputError`: "… is a video, not an image." A GIF sent as `image` is accepted |

`InvalidInputError` already shows as "Buffer refused this idea", and Resend uploads again (#161), so a missing asset needs
no code of its own.

## Not tested

- **A key without `assets:write`.** The only key had the scope. #161 relies on the guide here: `403`, with the scope named
  in `WWW-Authenticate`.
- **An asset from another account.** An ID that doesn't exist says "not found", and the guide says the same for one that
  belongs to another organization.
- **Files near 100 MB**, which [#170](https://github.com/southp/buffer-snap/issues/170) covers, and real video from an
  iPhone.

## How this was tested

Each file went up with the single request in [Buffer's guide](https://developers.buffer.com/guides/hosting-media.md), then
into `createIdea`, with one `media` entry per file:

```graphql
mutation {
  createIdea(
    input: {
      organizationId: "<organization>"
      content: { text: "A test", media: [{ id: "<asset>", type: image }, { id: "<asset>", type: video }] }
    }
  ) {
    __typename
    ... on Idea { content { media { type } } }
    ... on MutationError { message }
  }
}
```

The stored files were downloaded from `source` and their metadata read back. The API has no way to delete an idea, so the
owner checked the test ideas in Buffer Create, then removed them by hand.
