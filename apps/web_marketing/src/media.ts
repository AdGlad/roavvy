// Large media lives in Firebase Storage (roavvy-prod), not in Hosting.
// The object is readable only through its download-token URL: the bucket
// itself is not public or listable. Source file: apps/promo_video/release/.
// To replace it, re-upload with a new token (see apps/promo_video/README.md).
export const PROMO_VIDEO_URL =
  'https://firebasestorage.googleapis.com/v0/b/roavvy-prod.firebasestorage.app/o/marketing%2Froavvy_promo_9x16.mp4?alt=media&token=8aec5815-91e7-47c5-8324-dbf4e4f4a3c9'
export const PROMO_POSTER = '/images/promo-poster.jpg'
