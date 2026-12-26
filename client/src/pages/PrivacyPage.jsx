import { Link } from 'react-router-dom';
import usePageTitle from '../hooks/usePageTitle.js';
import { CONTACT_EMAIL, mailLink } from '../lib/contact.js';

export default function PrivacyPage() {
  usePageTitle('Privacy');

  return (
    <div className="page page-narrow">
      <div className="page-head">
        <div>
          <h1>Privacy</h1>
          <p className="page-sub">
            For thewaitfamily.com and the Wait Family iPhone app. Last updated December 26, 2026.
          </p>
        </div>
      </div>

      <div className="prose">
        <p>
          This is a family cookbook. There are no ads, no accounts for visitors, and no tracking or analytics. We
          don&rsquo;t sell what you send us.
        </p>

        <h2>What you send us</h2>
        <ul>
          <li>
            <strong>Recipes.</strong> The recipe, any photo link, and your name if you add it.
          </li>
          <li>
            <strong>&ldquo;I made this.&rdquo;</strong> We add one to the recipe&rsquo;s public count, and keep your
            name and note if you add them.
          </li>
          <li>
            <strong>Emails.</strong> Your address and whatever you write, which we use to reply.
          </li>
        </ul>
        <p>
          We read recipes and notes before they go up. Once approved, they and the name on them are public. Names are
          always optional.
        </p>

        <h2>What stays on your device</h2>
        <p>
          Checkmarks, saved recipes, timers, and the name you last used for a note are kept in your browser or on your
          iPhone. We don&rsquo;t receive them. In the app, photos of recipe cards are turned into text on the phone, and
          a recipe you import from a link is loaded straight from that website.
        </p>
        <p>
          If you use the grocery list, the app adds ingredients to the Apple Reminders list you pick and checks what is
          already on it. That stays between the app and Reminders, and the items stay there if you delete the app.
        </p>
        <p>
          If you turn on hands-free cooking, the app uses the microphone to listen for words like &ldquo;next&rdquo; and
          &ldquo;back&rdquo; while cook mode is open. Your iPhone turns the speech into text itself. Nothing you say is
          recorded, saved or sent to us, Apple or anyone else.
        </p>

        <h2>Technical information</h2>
        <p>
          Like any website, ours receives your internet address when you visit. We use it for a short time to stop
          spam, and don&rsquo;t save it with what you send. The only cookie is for the family member who signs in to
          approve recipes.
        </p>

        <h2>Other companies involved</h2>
        <ul>
          <li>Vercel hosts the site and Turso hosts its database. They handle this information to run the site for us.</li>
          <li>The website loads its fonts from Google.</li>
          <li>
            Some recipe photos come from other websites, and Wait Room posts and photos come from Google&rsquo;s
            Blogger. Those sites receive your internet address when a photo loads. Videos and links open on their own
            sites, which have their own policies.
          </li>
        </ul>

        <h2>How long we keep things</h2>
        <p>
          We keep recipes, names and notes until they&rsquo;re removed. To see, correct or delete something you sent, or
          something about you or your child, email <a href={mailLink('Privacy request')}>{CONTACT_EMAIL}</a>. You
          don&rsquo;t need to give a reason. Deleting the app removes what it kept on your phone.
        </p>

        <h2>Changes</h2>
        <p>
          If this changes, we&rsquo;ll update this page and the date at the top. Questions?{' '}
          <Link to="/support">Contact us</Link>.
        </p>
      </div>
    </div>
  );
}
