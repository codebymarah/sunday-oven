// Sunday Oven front end (UI)
// The page never calculates prices. It sends the items to the API,
// the API passes them to COBOL, and the page shows the result.

const peso = (n) => '₱' + Number(n).toLocaleString('en-PH', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

let products = [];
let quantities = {};      // product code -> quantity typed by the customer
let lastResult = null;    // last answer from COBOL (through the API)
let activeCategory = 'All';
let quoteTimer = null;

const el = (id) => document.getElementById(id);

async function loadProducts() {
  const res = await fetch('/api/products');
  products = await res.json();
  renderProducts();
}

function stockBadge(stock) {
  if (stock === 0) return '<span class="stock out">Sold out</span>';
  if (stock <= 5) return `<span class="stock low">Only ${stock} left!</span>`;
  return `<span class="stock">${stock} available</span>`;
}

function renderProducts() {
  const grid = el('products');
  const visible = products.filter((p) => activeCategory === 'All' || p.category === activeCategory);
  grid.innerHTML = visible.map((p) => {
    const qty = quantities[p.code] ?? '';
    const line = lastResult?.items?.find((i) => i.code === p.code);
    const hasError = line && line.status !== 'OK';
    return `
      <article class="card ${qty && qty !== '0' ? 'selected' : ''} ${hasError ? 'has-error' : ''}" data-category="${p.category}" data-code="${p.code}">
        <div class="card-art" aria-hidden="true">${p.emoji}</div>
        <div class="card-top">
          <span class="tag">${p.category}</span>
          ${stockBadge(p.stock)}
        </div>
        <h3>${p.name}</h3>
        <p class="desc">${p.description}</p>
        <div class="card-bottom">
          <span class="price">${peso(p.price)}</span>
          <div class="stepper">
            <button type="button" aria-label="Remove one ${p.name}" data-step="-1" data-code="${p.code}">−</button>
            <input type="text" inputmode="numeric" aria-label="Quantity of ${p.name}" data-code="${p.code}" value="${qty}" placeholder="0" ${p.stock === 0 ? 'disabled' : ''}>
            <button type="button" aria-label="Add one ${p.name}" data-step="1" data-code="${p.code}" ${p.stock === 0 ? 'disabled' : ''}>+</button>
          </div>
        </div>
        ${hasError ? `<p class="card-error">${line.status_text}</p>` : ''}
      </article>`;
  }).join('');
}



document.addEventListener('click', (e) => {
  const step = e.target.closest('[data-step]');
  if (step) {
    const code = step.dataset.code;
    const current = parseInt(quantities[code] || '0', 10) || 0;
    const next = Math.max(0, current + Number(step.dataset.step));
    quantities[code] = next === 0 ? '' : String(next);
    const input = document.querySelector(`.stepper input[data-code="${code}"]`);
    if (input) input.value = quantities[code];
    updateCardStates();
    requestQuote();
  }
  const chip = e.target.closest('.chip');
  if (chip) {
    document.querySelectorAll('.chip').forEach((c) => c.classList.remove('active'));
    chip.classList.add('active');
    activeCategory = chip.dataset.category;
    renderProducts();
  }
});

document.addEventListener('input', (e) => {
  if (e.target.matches('.stepper input')) {
    quantities[e.target.dataset.code] = e.target.value.trim();
    requestQuote();
  }
});

function selectedItems() {
  return Object.entries(quantities)
    .filter(([, qty]) => qty !== '' && qty !== '0')
    .map(([code, qty]) => ({ code, qty }));
}



function requestQuote() {
  clearTimeout(quoteTimer);
  quoteTimer = setTimeout(getQuote, 250);
}

async function getQuote() {
  const items = selectedItems();
  if (items.length === 0) {
    lastResult = null;
    renderSummary();
    updateCardStates();
    return;
  }
  const res = await fetch('/api/quote', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ items }),
  });
  lastResult = await res.json();
  renderSummary();
  updateCardStates();
}

function updateCardStates() {
  document.querySelectorAll('.card').forEach((card) => {
    const code = card.dataset.code;
    const qty = quantities[code] ?? '';
    const line = lastResult?.items?.find((i) => i.code === code);
    const hasError = Boolean(line && line.status !== 'OK');
    card.classList.toggle('selected', qty !== '' && qty !== '0');
    card.classList.toggle('has-error', hasError);
    let error = card.querySelector('.card-error');
    if (hasError) {
      if (!error) {
        error = document.createElement('p');
        error.className = 'card-error';
        card.appendChild(error);
      }
      error.textContent = line.status_text;
    } else if (error) {
      error.remove();
    }
  });
}

async function placeOrder() {
  const button = el('place-order');
  button.disabled = true;
  button.textContent = 'Placing your order...';
  const res = await fetch('/api/order', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ items: selectedItems() }),
  });
  const result = await res.json();
  button.textContent = 'Place order';
  if (result.summary?.status === 'ACCEPTED') {
    showReceipt(result);
    quantities = {};
    lastResult = null;
    await loadProducts();
    renderSummary();
  } else {
    lastResult = result;
    renderSummary();
    updateCardStates();
  }
}



function lineHtml(item, rejected = false) {
  const ok = item.status === 'OK';
  return `
    <div class="line ${ok ? '' : 'error'}">
      <span class="line-name">${item.name}</span>
      <span class="line-total">${!ok ? '!' : rejected ? '—' : peso(item.line_total)}</span>
      <span class="line-calc">${ok ? `${item.qty} × ${peso(item.price)}` : item.status_text}</span>
    </div>`;
}

function totalsHtml(s) {
  return `
    <div><dt>Items</dt><dd>${s.total_items}</dd></div>
    <div><dt>Subtotal</dt><dd>${peso(s.subtotal)}</dd></div>
    <div><dt>Sunday Sweet Deal</dt><dd>${s.discount > 0 ? '−' + peso(s.discount) : peso(0)}</dd></div>
    <div><dt>Delivery fee</dt><dd>${s.delivery_fee === 0 ? 'FREE' : peso(s.delivery_fee)}</dd></div>
    <div class="grand"><dt>Total</dt><dd>${peso(s.total)}</dd></div>`;
}

function renderSummary() {
  const lines = el('summary-lines');
  const message = el('message');
  const button = el('place-order');

  if (!lastResult || !lastResult.summary) {
    lines.innerHTML = '<p class="empty">Your basket is empty. Add a treat to get started!</p>';
    el('total-items').textContent = '0';
    ['subtotal', 'discount', 'delivery', 'total'].forEach((id) => (el(id).textContent = peso(0)));
    message.textContent = '';
    button.disabled = true;
    return;
  }

  const s = lastResult.summary;
  lines.innerHTML = lastResult.items.map((i) => lineHtml(i, s.status !== 'ACCEPTED')).join('');
  el('total-items').textContent = s.total_items;
  el('subtotal').textContent = peso(s.subtotal);
  el('discount').textContent = s.discount > 0 ? '−' + peso(s.discount) : peso(0);
  el('delivery').textContent = s.status === 'ACCEPTED' && s.delivery_fee === 0 ? 'FREE' : peso(s.delivery_fee);
  el('total').textContent = peso(s.total);
  message.textContent = s.message.replace(/\bP(?=\d)/g, '₱');
  message.classList.toggle('error', s.status !== 'ACCEPTED');
  button.disabled = s.status !== 'ACCEPTED';

}

function showReceipt(result) {
  el('receipt-number').textContent = result.order_number;
  el('receipt-lines').innerHTML = result.items.map((i) => lineHtml(i)).join('');
  el('receipt-totals').innerHTML = totalsHtml(result.summary);
  el('receipt').hidden = false;
  el('close-receipt').focus();
}

el('close-receipt').addEventListener('click', () => { el('receipt').hidden = true; });
el('place-order').addEventListener('click', placeOrder);
el('reset').addEventListener('click', async () => {
  await fetch('/api/reset', { method: 'POST' });
  quantities = {};
  lastResult = null;
  await loadProducts();
  renderSummary();
});

loadProducts();