import { Link, useSearchParams } from 'react-router-dom';
import usePageTitle from '../hooks/usePageTitle.js';
import { CONTACT_EMAIL, mailLink, reportFrom } from '../lib/contact.js';

export default function SupportPage() {
  const [params] = useSearchParams();
  const report = reportFrom(params);
  usePageTitle(report ? 'Report a problem' : 'Contact');

  return (
    <div className="page page-narrow">
      <div className="page-head">
        <div>
          <h1>{report ? 'Report a problem' : 'Contact us'}</h1>
          <p className="page-sub">
            {report
              ? 'Tell us what’s wrong and we’ll fix it or take it down.'
              : 'Questions, corrections, or something that shouldn’t be here? Write to us.'}
          </p>
        </div>
      </div>

      <div className="prose">
        {report ? (
          <>
            <p>
              You&rsquo;re reporting <Link to={report.path}>{report.label}</Link>. The email already says which one it
              is, so just add what&rsquo;s wrong.
            </p>
            <a
              className="btn btn-primary btn-lg"
              href={mailLink(
                `Problem with ${report.label}`,
                `About: ${window.location.origin}${report.path} (${report.label})\n\nWhat's wrong:\n`
              )}
            >
              Email the report
            </a>
            <p>
              If your email doesn&rsquo;t open, write to <strong>{CONTACT_EMAIL}</strong> and mention {report.label}.
            </p>
          </>
        ) : (
          <>
            <a className="btn btn-primary btn-lg" href={mailLink('The Wait Family')}>
              Email us
            </a>
            <p>
              Or write to <strong>{CONTACT_EMAIL}</strong>.
            </p>

            <h2>Report something</h2>
            <p>
              Every recipe, family note and story has a report link under it. Use it for anything offensive, wrong,
              private, or copied without permission. For a Wait Room blog post, email us its title.
            </p>

            <h2>Take something down</h2>
            <p>
              If you&rsquo;re named or pictured here and would rather not be, or you want something you sent removed,
              email us and we&rsquo;ll take care of it.
            </p>
          </>
        )}
        <p>
          <Link to="/privacy">How we handle your information</Link>
        </p>
      </div>
    </div>
  );
}
