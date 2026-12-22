(() => {
  'use strict';

  const API_BASE = window.GEOSWAP_API_BASE || '/api';
  const tokenKey = 'geoswap_admin_token';
  const idleTimeoutMs = 15 * 60 * 1000;
  const state = { token: sessionStorage.getItem(tokenKey), tab: 'users' };
  let idleTimer;
  const elements = {
    loginView: document.querySelector('#login-view'),
    loginForm: document.querySelector('#login-form'),
    loginError: document.querySelector('#login-error'),
    consoleView: document.querySelector('#console-view'),
    sessionActions: document.querySelector('#session-actions'),
    roleBadge: document.querySelector('#role-badge'),
    queue: document.querySelector('#queue-content'),
    notice: document.querySelector('#global-notice'),
  };

  async function request(path, options = {}) {
    const response = await fetch(`${API_BASE}${path}`, {
      ...options,
      headers: {
        ...(options.body ? { 'Content-Type': 'application/json' } : {}),
        ...(state.token ? { Authorization: `Bearer ${state.token}` } : {}),
        ...options.headers,
      },
    });
    const body = await response.json().catch(() => ({}));
    if (!response.ok) {
      if (response.status === 401) signOut();
      throw new Error(body.detail || `Request failed (${response.status})`);
    }
    return body;
  }

  function node(tag, className, text) {
    const element = document.createElement(tag);
    if (className) element.className = className;
    if (text !== undefined) element.textContent = text;
    return element;
  }

  function button(label, className, action) {
    const element = node('button', `button button-small ${className}`, label);
    element.type = 'button';
    element.addEventListener('click', action);
    return element;
  }

  function recordCard(title, details, actions = [], images = []) {
    const card = node('article', 'record');
    const main = node('div', 'record-main');
    main.append(node('h3', '', title));
    details.forEach((detail) => {
      if (detail !== null && detail !== undefined && String(detail).length) {
        main.append(node('p', '', String(detail)));
      }
    });
    if (images.length) {
      const row = node('div', 'thumbnail-row');
      images.filter(Boolean).forEach((src) => {
        const image = document.createElement('img');
        image.src = src.startsWith('http') ? src : `${API_BASE}${src}`;
        image.alt = 'Submitted image';
        image.loading = 'lazy';
        image.onerror = () => image.remove();
        row.append(image);
      });
      main.append(row);
    }
    const actionGroup = node('div', 'record-actions');
    actions.forEach((action) => actionGroup.append(action));
    card.append(main, actionGroup);
    return card;
  }

  function renderQueue(title, subtitle, entries) {
    elements.queue.replaceChildren();
    const heading = node('div', 'queue-heading');
    heading.append(node('h2', '', title), node('span', '', subtitle));
    const list = node('div', 'card-list');
    if (!entries.length) {
      list.append(node('div', 'empty', 'Nothing needs review right now.'));
    } else {
      entries.forEach((entry) => list.append(entry));
    }
    elements.queue.append(heading, list);
  }

  function notify(message, type = 'success') {
    elements.notice.textContent = message;
    elements.notice.className = `notice ${type === 'error' ? 'notice-error' : 'notice-success'}`;
    elements.notice.hidden = false;
  }

  async function withReason(title, action) {
    const reason = window.prompt(`${title}\n\nEnter a reason for the audit log:`);
    if (reason === null) return;
    if (!reason.trim()) {
      notify('A reason is required before recording a moderation action.', 'error');
      return;
    }
    await action(reason.trim());
  }

  async function loadUsers() {
    const data = await request('/admin/queue/users');
    document.querySelector('#users-count').textContent = data.users.length;
    renderQueue('Pending member verification', `${data.users.length} waiting`, data.users.map((user) => {
      const actions = [
        button('Approve', 'button-approve', () => withReason('Approve this member?', async (reason) => {
          await request(`/admin/users/${user.user_id}/moderate`, {
            method: 'POST',
            body: JSON.stringify({ action: 'Approve', reason }),
          });
          notify(`${user.full_name} approved.`);
          await loadUsers();
        })),
        button('Reject', 'button-danger', () => withReason('Reject this registration?', async (reason) => {
          await request(`/admin/users/${user.user_id}/moderate`, {
            method: 'POST',
            body: JSON.stringify({ action: 'Reject', reason }),
          });
          notify(`${user.full_name} rejected.`);
          await loadUsers();
        })),
      ];
      return recordCard(
        user.full_name,
        [`Phone: ${user.phone_number}`, `Submitted: ${formatDate(user.created_at)}`],
        actions,
        user.profile_picture_path ? [user.profile_picture_path] : [],
      );
    }));
  }

  async function loadReports() {
    const data = await request('/admin/queue/reports');
    document.querySelector('#reports-count').textContent = data.reports.length;
    renderQueue('Reported listings', `${data.reports.length} open reports`, data.reports.map((report) => {
      const actions = [
        button('Dismiss report', 'button-muted', () => withReason('Dismiss this report?', async (reason) => {
          await request(`/admin/queue/reports/${report.report_id}/resolve`, {
            method: 'POST',
            body: JSON.stringify({ action: 'Dismiss', reason }),
          });
          notify('Report dismissed and logged.');
          await loadReports();
        })),
        button('Remove listing', 'button-danger', () => withReason('Remove this listing from discovery?', async (reason) => {
          await request(`/admin/queue/reports/${report.report_id}/resolve`, {
            method: 'POST',
            body: JSON.stringify({ action: 'Remove Listing', reason }),
          });
          notify('Listing removed from discovery and action logged.');
          await loadReports();
        })),
      ];
      return recordCard(
        report.listing_title,
        [
          `Report #${report.report_id} • ${formatDate(report.created_at)}`,
          `Reported by: ${report.reporter_name}`,
          `Reason: ${report.reason}`,
          report.listing_description,
        ],
        actions,
        report.image_paths,
      );
    }));
  }

  async function loadListings() {
    const data = await request('/admin/queue/listings');
    renderQueue('Listing moderation', `${data.listings.length} listings`, data.listings.map((listing) => {
      const actions = [
        button('Remove listing', 'button-danger', () => withReason('Remove this listing from discovery?', async (reason) => {
          await request(`/admin/listings/${listing.item_id}`, {
            method: 'DELETE',
            body: JSON.stringify({ action: 'Suspend', reason }),
          });
          notify('Listing removed and action logged.');
          await loadListings();
        })),
      ];
      return recordCard(
        listing.title,
        [
          `#${listing.item_id} • ${listing.category} • ${listing.item_condition} • ${listing.listing_status}`,
          `Owner: ${listing.owner_name} (${listing.owner_phone})`,
          listing.description,
        ],
        actions,
        listing.image_paths,
      );
    }));
  }

  async function loadLogs() {
    const data = await request('/admin/logs?limit=200');
    renderQueue('Administrator audit log', `${data.logs.length} recent actions`, data.logs.map((log) => recordCard(
      log.action_taken,
      [
        `By ${log.actor_name} • ${formatDate(log.logged_at)}`,
        log.target_user_id ? `Member #${log.target_user_id}` : null,
        log.target_item_id ? `Listing #${log.target_item_id}` : null,
        `Reason: ${log.reason}`,
      ],
    )));
  }

  function formatDate(value) {
    if (!value) return 'Date unavailable';
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? String(value) : date.toLocaleString();
  }

  async function loadTab() {
    elements.queue.replaceChildren(node('div', 'loading', 'Loading moderation data…'));
    try {
      if (state.tab === 'users') await loadUsers();
      if (state.tab === 'reports') await loadReports();
      if (state.tab === 'listings') await loadListings();
      if (state.tab === 'logs') await loadLogs();
      elements.notice.hidden = true;
    } catch (error) {
      elements.queue.replaceChildren(node('div', 'notice notice-error', error.message));
    }
  }

  function showConsole(role) {
    elements.loginView.hidden = true;
    elements.consoleView.hidden = false;
    elements.sessionActions.hidden = false;
    elements.roleBadge.textContent = role;
    resetIdleTimer();
    loadTab();
  }

  function signOut() {
    clearTimeout(idleTimer);
    state.token = null;
    sessionStorage.removeItem(tokenKey);
    elements.loginView.hidden = false;
    elements.consoleView.hidden = true;
    elements.sessionActions.hidden = true;
  }

  function resetIdleTimer() {
    clearTimeout(idleTimer);
    if (!state.token || elements.consoleView.hidden) return;
    idleTimer = setTimeout(() => {
      signOut();
      elements.loginError.textContent = 'You were signed out after 15 minutes of inactivity.';
      elements.loginError.hidden = false;
    }, idleTimeoutMs);
  }

  async function validateSavedSession() {
    if (!state.token) return;
    try {
      const profile = await request('/auth/me');
      if (!['Admin', 'DEO'].includes(profile.account_role)) {
        signOut();
        elements.loginError.textContent = 'This account does not have moderator access.';
        elements.loginError.hidden = false;
        return;
      }
      showConsole(profile.account_role);
    } catch (_) {
      signOut();
    }
  }

  elements.loginForm.addEventListener('submit', async (event) => {
    event.preventDefault();
    elements.loginError.hidden = true;
    const buttonElement = elements.loginForm.querySelector('button[type="submit"]');
    buttonElement.disabled = true;
    try {
      const form = new FormData(elements.loginForm);
      const tokenData = await request('/auth/login', {
        method: 'POST',
        body: JSON.stringify({
          phone_number: form.get('phone'),
          password: form.get('password'),
        }),
      });
      state.token = tokenData.access_token;
      sessionStorage.setItem(tokenKey, state.token);
      const profile = await request('/auth/me');
      if (!['Admin', 'DEO'].includes(profile.account_role)) {
        signOut();
        throw new Error('This account does not have moderator access.');
      }
      showConsole(profile.account_role);
    } catch (error) {
      elements.loginError.textContent = error.message;
      elements.loginError.hidden = false;
      if (!state.token) buttonElement.disabled = false;
    } finally {
      buttonElement.disabled = false;
    }
  });

  document.querySelectorAll('.tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      state.tab = tab.dataset.tab;
      document.querySelectorAll('.tab').forEach((buttonElement) => {
        buttonElement.classList.toggle('active', buttonElement === tab);
      });
      loadTab();
    });
  });
  document.querySelector('#refresh-button').addEventListener('click', loadTab);
  document.querySelector('#logout-button').addEventListener('click', signOut);
  ['pointerdown', 'keydown', 'scroll', 'touchstart'].forEach((eventName) => {
    window.addEventListener(eventName, resetIdleTimer, { passive: true });
  });
  validateSavedSession();
})();
