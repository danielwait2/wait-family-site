import { Link } from 'react-router-dom';

export default function ReportLink({ query, children }) {
  return (
    <Link to={`/support?${query}`} className="report-link">
      {children}
    </Link>
  );
}
