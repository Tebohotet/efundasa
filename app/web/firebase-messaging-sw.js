// Chat notifications in the browser (efunda_chat). Must sit at the root of the site.
// /__/firebase/init.js is served by Firebase Hosting with the settings of the project the site is deployed to
// (dev or prod), so this file needs no keys. It does not work with `flutter run -d chrome`: test web
// notifications on the deployed site.
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');
importScripts('/__/firebase/init.js');

const messaging = firebase.messaging();

// Tab closed or in the background: show the notification. With the tab open, the app shows its own banner.
messaging.onBackgroundMessage((payload) => {
  const title = (payload.notification && payload.notification.title) || 'eFundaSA';
  const body = (payload.notification && payload.notification.body) || '';
  self.registration.showNotification(title, { body, icon: '/icons/Icon-192.png', data: payload.data || {} });
});
