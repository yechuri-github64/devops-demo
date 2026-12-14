'use client';
// BookNook UI. Runs in the BROWSER, so every fetch goes to the same host:
// http://localhost:8088/api/...  -> nginx -> the right backend container.
import { useEffect, useState } from 'react';

const box = { background: '#fff', borderRadius: 8, padding: 16, marginBottom: 16,
              boxShadow: '0 1px 3px rgba(0,0,0,.1)' };

async function api(path, options) {
  const res = await fetch(path, {
    headers: { 'Content-Type': 'application/json' }, cache: 'no-store', ...options });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(body.error || `${path} returned ${res.status}`);
  return body;
}

export default function Home() {
  const [books, setBooks] = useState([]);
  const [report, setReport] = useState(null);
  const [stats, setStats] = useState({});
  const [recs, setRecs] = useState(null);
  const [msg, setMsg] = useState('');
  const [customer, setCustomer] = useState('student');
  const [form, setForm] = useState({ title: '', author: '', genre: 'DevOps', price: '', stock: '' });

  async function load() {
    try {
      setBooks(await api('/api/books'));
      setReport(await api('/api/reports/sales'));
      setStats(await api('/api/stats'));
    } catch (e) { setMsg(e.message); }
  }

  useEffect(() => {
    api('/api/events/page_view', { method: 'POST' }).catch(() => {});
    load();
  }, []);

  async function addBook(e) {
    e.preventDefault();
    try {
      await api('/api/books', { method: 'POST', body: JSON.stringify({
        ...form, price: Number(form.price), stock: Number(form.stock) }) });
      setMsg(`Added "${form.title}"`);
      setForm({ ...form, title: '', author: '', price: '', stock: '' });
      load();
    } catch (e) { setMsg(e.message); }
  }

  async function order(book) {
    try {
      const o = await api('/api/orders', { method: 'POST', body: JSON.stringify({
        bookId: book.id, customer, quantity: 1 }) });
      setMsg(`Order #${o.id} placed: ${book.title}`);
      setRecs(await api(`/api/recommendations?bookId=${book.id}`));
      load();
    } catch (e) { setMsg(e.message); }
  }

  const input = (k, ph, w = 140) => (
    <input placeholder={ph} value={form[k]} style={{ width: w, marginRight: 6 }}
           onChange={(e) => setForm({ ...form, [k]: e.target.value })} required />
  );

  return (
    <main style={{ maxWidth: 900, margin: '0 auto', padding: 24 }}>
      <h1>BookNook</h1>
      <p style={{ color: '#555' }}>
        Next.js UI &rarr; nginx &rarr; Java (catalog), .NET (orders), Python (insights), Go (stats)
        &rarr; Postgres + Redis
      </p>
      {msg && <div style={{ ...box, background: '#eef6ff' }}>{msg}</div>}

      <section style={box}>
        <h2>Books <small style={{ color: '#888' }}>(catalog-java)</small></h2>
        <label>Ordering as: <input value={customer} onChange={(e) => setCustomer(e.target.value)} /></label>
        <table style={{ width: '100%', marginTop: 8, borderCollapse: 'collapse' }}>
          <thead><tr><th align="left">Title</th><th align="left">Genre</th>
            <th align="right">Price</th><th align="right">Stock</th><th /></tr></thead>
          <tbody>
            {books.map((b) => (
              <tr key={b.id} style={{ borderTop: '1px solid #eee' }}>
                <td>{b.title}<br /><small style={{ color: '#888' }}>{b.author}</small></td>
                <td>{b.genre}</td><td align="right">&#8377;{b.price}</td><td align="right">{b.stock}</td>
                <td align="right">
                  <button disabled={b.stock < 1} onClick={() => order(b)}>Buy 1</button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        <form onSubmit={addBook} style={{ marginTop: 12 }}>
          {input('title', 'Title', 180)}{input('author', 'Author')}{input('genre', 'Genre', 100)}
          {input('price', 'Price', 70)}{input('stock', 'Stock', 60)}
          <button type="submit">Add book</button>
        </form>
      </section>

      {recs && (
        <section style={box}>
          <h2>You may also like <small style={{ color: '#888' }}>(insights-python)</small></h2>
          <ul>{recs.recommendations.map((r) => (
            <li key={r.id}>{r.title} &mdash; {r.genre}, {r.unitsSold} sold</li>))}</ul>
        </section>
      )}

      <section style={box}>
        <h2>Sales report <small style={{ color: '#888' }}>(insights-python &larr; orders-dotnet)</small></h2>
        {report && <p>{report.orders} orders, total &#8377;{report.totalRevenue}</p>}
        <ul>{report?.books.map((r) => (
          <li key={r.bookId}>{r.title}: {r.units} sold, &#8377;{r.revenue}</li>))}</ul>
      </section>

      <section style={box}>
        <h2>Live counters <small style={{ color: '#888' }}>(stats-go + Redis)</small></h2>
        <pre>{JSON.stringify(stats, null, 2)}</pre>
      </section>
    </main>
  );
}
