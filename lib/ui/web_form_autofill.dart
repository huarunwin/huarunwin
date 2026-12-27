// Android WebView maps HTML autocomplete tokens to the system autofill service.
// Only supply missing field metadata. WebView owns filling and form submission.
const androidLoginHints = r'''
(() => {
  if (window !== window.top || location.protocol !== 'https:' ||
      !window.isSecureContext || window.__huarunLoginHints) return;
  window.__huarunLoginHints = true;

  const accountName = /^(user(name)?|e-?mail|account|login|phone|mobile|tel)$/i;

  function annotate(form) {
    if (!form || form.matches('[autocomplete="off" i]')) return;
    const inputs = Array.from(form.elements).filter(el => el instanceof HTMLInputElement);
    const passwords = inputs.filter(el => el.type === 'password');
    if (passwords.length !== 1) return;
    const password = passwords[0];
    const current = password.matches('[autocomplete~="current-password" i]');
    if (!current && password.hasAttribute('autocomplete')) return;
    if (form.querySelector('[formaction], [autocomplete~="new-password" i]')) return;

    let action;
    try {
      action = new URL(form.action, document.baseURI);
    } catch (_) {
      return;
    }
    if (action.protocol !== 'https:' || action.origin !== location.origin) return;
    const purpose = [
      form.id, form.name, password.name, password.id,
      action.pathname, location.pathname, location.hash.split('?')[0]
    ].join(' ');
    if (/register|registration|sign[-_ ]?up|reset|recover|forgot|(?:change|new|confirm)[-_ ]?pass/i.test(purpose)) return;
    if (!current && !/log[-_ ]?in|sign[-_ ]?in/i.test(purpose)) return;

    const accounts = inputs.slice(0, inputs.indexOf(password)).filter(el =>
      ['text', 'email', 'tel'].includes(el.type) &&
      (el.hasAttribute('autocomplete')
        ? el.matches('[autocomplete~="username" i], [autocomplete~="email" i]')
        : el.type === 'email' || accountName.test(el.name) || accountName.test(el.id)));
    if (accounts.length !== 1) return;
    const account = accounts[0];
    if (current && account.hasAttribute('autocomplete')) return;
    if ([account, password].some(el => el.matches(':disabled, [readonly]') ||
        !el.getClientRects().length || getComputedStyle(el).visibility !== 'visible')) return;
    if (!account.hasAttribute('autocomplete')) account.autocomplete = 'username';
    if (!password.hasAttribute('autocomplete')) password.autocomplete = 'current-password';
  }

  // Login dialogs can appear after the initial document has loaded.
  function onInput(event) {
    if (event.target instanceof HTMLInputElement) annotate(event.target.form);
  }
  document.addEventListener('pointerdown', onInput, true);
  document.addEventListener('focus', onInput, true);
  for (const form of document.forms) annotate(form);
})();
''';
