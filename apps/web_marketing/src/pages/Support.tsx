import { CONTACT_EMAIL } from '../site'

const topics = [
  {
    icon: '⬇️',
    title: 'App download and installation',
    faqs: [
      {
        q: 'Where can I download Roavvy?',
        a: 'Roavvy is on the Apple App Store. It is free to download and requires iOS 16.0 or later. See roavvy.com/download for the link.',
      },
      {
        q: 'What iOS version is required?',
        a: 'Roavvy requires iOS 16.0 or later. It is compatible with iPhone and iPad. We recommend keeping your device updated to the latest iOS version for the best experience.',
      },
      {
        q: 'Is Roavvy available on Android?',
        a: 'Roavvy is currently iOS-only. Android support is on our roadmap. Sign up via the app or follow us for updates when Android launches.',
      },
      {
        q: "The app won't install on my device",
        a: 'Make sure your device is running iOS 16.0 or later. Try restarting your device and attempting the download again. If the issue continues, check that you have sufficient storage space and a stable internet connection, then contact us if it still does not resolve.',
      },
    ],
  },
  {
    icon: '📸',
    title: 'Photo scanning',
    faqs: [
      {
        q: 'Why does Roavvy need photo library access?',
        a: 'Roavvy reads GPS coordinates embedded in your photo metadata to detect the countries you have visited. It does not access photo content, faces, or any visual data, only location coordinates. Your photos are never uploaded anywhere.',
      },
      {
        q: 'How long does scanning take?',
        a: 'Scanning 2,000 photos typically takes 10 to 30 seconds depending on your device. Larger libraries may take a little longer on the first scan. All subsequent scans are incremental and significantly faster.',
      },
      {
        q: 'Not all my countries are showing up',
        a: 'Countries are detected using GPS coordinates embedded in your photos. If a trip is missing, those photos may not have had location services enabled at the time. You can manually add or edit countries directly in the app. Make sure photo library access is set to "Full Access" in Settings > Privacy & Security > Photos > Roavvy.',
      },
      {
        q: "My recent photos haven't been detected",
        a: 'Tap "Rescan" in the app to pick up newly added photos. If photos are still missing, check that location services were enabled on your camera at the time of the trip, and that Roavvy has Full Access to your photo library in your device settings.',
      },
    ],
  },
  {
    icon: '🔒',
    title: 'Privacy and data',
    faqs: [
      {
        q: 'Are my photos uploaded to any server?',
        a: 'No. Roavvy reads GPS metadata entirely on your device. Your photos never leave your phone, not even as thumbnails, previews, or compressed copies. This is a core design principle, not an afterthought.',
      },
      {
        q: 'What data does Roavvy store?',
        a: 'Roavvy stores derived travel data (country codes and visit dates) locally on your device. If you create an account, this data may be synced securely to your account for backup. No photo content, images, or raw GPS tracks are ever stored or transmitted.',
      },
      {
        q: 'How do I delete my travel data?',
        a: `You can delete all your travel history from Settings within the app. To permanently delete your account and all associated data, email us at ${CONTACT_EMAIL} and we will process the deletion within 30 days, in line with your rights under GDPR.`,
      },
      {
        q: 'Does Roavvy share my location history?',
        a: 'No. Roavvy does not share, sell, or transmit your location history to any third party, including advertisers. Your travel data is private by design and is never used for targeted advertising.',
      },
    ],
  },
  {
    icon: '👕',
    title: 'T-shirts and orders',
    faqs: [
      {
        q: 'How do I order a T-shirt?',
        a: 'In the app, open the Tees tab and choose a country. Pick a design for the front and one for the back, choose where each prints (chest, full front, upper back or collar), then the shirt (T-shirt, racerback or micro-rib tank), colour, size and the country to ship to. You see the shirt from both sides, the shipping cost and the delivery time before you add it to your cart. In the cart, the official print preview appears within seconds; then check out securely. Your order goes straight to our print partner, Printful, to be made.',
      },
      {
        q: 'How much does a T-shirt cost?',
        a: 'Prices are shown in the app and at checkout before you pay, including any shipping and taxes. There are no hidden fees.',
      },
      {
        q: 'Where do you ship, and how long does it take?',
        a: 'We currently ship to the United Kingdom, Australia and New Zealand, with more countries coming. Each shirt is printed to order; the app shows the shipping cost and an estimated delivery time before you add it to your cart, and most orders arrive within 3 to 10 business days after printing. You will receive a tracking number by email once your order ships.',
      },
      {
        q: 'Can I change or cancel my order?',
        a: `Contact us at ${CONTACT_EMAIL} straight away. We can change or cancel an order until it goes into production. After that each T-shirt is already being printed for you, so it can no longer be changed.`,
      },
      {
        q: 'My order arrived damaged or incorrect',
        a: `We are sorry about that. Please email ${CONTACT_EMAIL} within 14 days of receiving your order, with your order number and clear photos of the problem, and we will arrange a replacement or a refund.`,
      },
      {
        q: "I can't see T-shirts in the app",
        a: 'T-shirts are currently available in the United Kingdom, Australia and New Zealand. Make sure you have the latest version of Roavvy from the App Store.',
      },
    ],
  },
  {
    icon: '💳',
    title: 'Payments and billing',
    faqs: [
      {
        q: 'Is Roavvy free?',
        a: 'Yes. Roavvy is free to download and use. There are no subscriptions, no premium features and no paywalls. The only thing you can buy is an optional T-shirt.',
      },
      {
        q: 'How do I pay for a T-shirt?',
        a: 'At the secure checkout in the app, run by Shopify. You can pay with Visa, Mastercard, American Express, Apple Pay, Google Pay or Shop Pay. Roavvy never sees or stores your card details.',
      },
      {
        q: 'I was charged by someone claiming to be Roavvy',
        a: `If you see an unexpected charge, please contact us immediately at ${CONTACT_EMAIL} with details of the charge and we will investigate and resolve the issue as quickly as possible.`,
      },
    ],
  },
  {
    icon: '🐛',
    title: 'Bug reports',
    faqs: [
      {
        q: 'The app crashed or froze',
        a: `Force-close the app by swiping it away in the app switcher, then reopen it. If the issue persists, restart your device. Please email us at ${CONTACT_EMAIL} with your device model, iOS version, and a description of what you were doing when it crashed.`,
      },
      {
        q: 'A feature is not working as expected',
        a: 'First check that you are running the latest version of Roavvy from the App Store. If the issue continues, contact support with a clear description of the feature, what you expected to happen, and what actually happened.',
      },
      {
        q: 'I found an incorrect country detection',
        a: `Country detection relies on GPS data embedded in your photos at the time they were taken. If a country has been incorrectly assigned, you can edit it manually in the app. If you believe there is a systematic error, please report it to ${CONTACT_EMAIL} so we can investigate.`,
      },
      {
        q: 'How do I report a bug?',
        a: `Email ${CONTACT_EMAIL} with your device model, iOS version, a clear description of the bug, and the steps needed to reproduce it. Screenshots or a short screen recording are extremely helpful and speed up our investigation significantly.`,
      },
    ],
  },
]

export default function Support() {
  return (
    <>
      <section className="bg-navy-900 pt-16 pb-24 text-center">
        <div className="max-w-3xl mx-auto px-4 sm:px-6 lg:px-8">
          <span className="section-label">Support</span>
          <h1 className="section-heading text-4xl md:text-5xl">How can we help?</h1>
          <p className="section-subheading">
            Find answers to common questions below, or reach us directly by email. We aim to reply within one business day.
          </p>
          <a
            href={`mailto:${CONTACT_EMAIL}`}
            className="btn-primary mt-8 text-base px-8 py-4 inline-flex"
          >
            <EmailIcon />
            {CONTACT_EMAIL}
          </a>
        </div>
      </section>

      <section className="bg-navy-950 py-24">
        <div className="max-w-4xl mx-auto px-4 sm:px-6 lg:px-8 space-y-16">
          {topics.map(({ icon, title, faqs }) => (
            <div key={title}>
              <div className="flex items-center gap-3 mb-8">
                <span className="text-3xl">{icon}</span>
                <h2 className="text-xl font-bold text-white">{title}</h2>
              </div>
              <div className="space-y-3">
                {faqs.map(({ q, a }) => (
                  <details
                    key={q}
                    className="group bg-navy-900 border border-slate-800 rounded-xl overflow-hidden"
                  >
                    <summary className="flex items-center justify-between gap-4 px-6 py-5 cursor-pointer list-none hover:bg-navy-800/60 transition-colors">
                      <span className="text-white font-medium text-sm">{q}</span>
                      <svg
                        className="w-4 h-4 text-slate-500 shrink-0 transition-transform group-open:rotate-180"
                        fill="none"
                        viewBox="0 0 24 24"
                        stroke="currentColor"
                      >
                        <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M19 9l-7 7-7-7" />
                      </svg>
                    </summary>
                    <div className="px-6 pb-5 pt-1 text-slate-400 text-sm leading-relaxed border-t border-slate-800/60">
                      {a}
                    </div>
                  </details>
                ))}
              </div>
            </div>
          ))}
        </div>
      </section>

      <section className="bg-navy-900 py-20 text-center">
        <div className="max-w-xl mx-auto px-4">
          <div className="text-5xl mb-6">✉️</div>
          <h2 className="text-2xl font-bold text-white mb-4">Still need help?</h2>
          <p className="text-slate-400 text-sm leading-relaxed mb-8">
            Send us an email and we'll get back to you within one business day. Please include your device model, iOS version, and a description of the issue.
          </p>
          <a
            href={`mailto:${CONTACT_EMAIL}`}
            className="btn-primary text-base px-8 py-4 inline-flex"
          >
            <EmailIcon />
            Email {CONTACT_EMAIL}
          </a>
        </div>
      </section>
    </>
  )
}

function EmailIcon() {
  return (
    <svg className="w-5 h-5" fill="none" viewBox="0 0 24 24" stroke="currentColor">
      <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M3 8l7.89 5.26a2 2 0 002.22 0L21 8M5 19h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v10a2 2 0 002 2z" />
    </svg>
  )
}
