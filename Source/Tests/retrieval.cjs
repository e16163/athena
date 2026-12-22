const plan=require('../Tutor.js')
const examples=[
 ['Why does Earth have different seasons?','axial tilt'],['Does shifting an arrow change its direction?','Sliding'],['Are my columns linearly dependent?','Linear independence'],['What does orthogonal projection mean?','Projection'],['Explain eigenvalues to a beginner','eigenvector'],['Can you trace recursion?','base case'],['Does a heavier object fall faster?','vacuum'],['What determines lunar phases?','Moon'],['Where is photosynthesis happening?','Photosynthesis'],['Are mutually exclusive events independent?','probabilities'],['Does correlation prove causation?','correlation'],['Can binary search handle duplicates?','midpoint'],['What happens to gas volume at fixed temperature?','pressure'],['What is elapsed time?','60 minutes']
]
const negatives=['time complexity of searching an unsorted list','Write about binary stars','help me search','my winter vacation','independent movies','probability of rain','events in Chicago','matrix multiplication','what is an arrow','how do I shift my car','tell me a story about a trip','plan a summer picnic','is the moon round','describe linear algebra','what does gas cost','what is a vector','how long is one minute in seconds','organize my schedule in minutes','seasons of a TV series','volume of a cube','a new plant in my garden']
let misses=0
for(const [q,w] of examples)if(!plan(q,[]).current.includes('Relevant principle:')||!plan(q,[]).current.includes(w)){console.log('miss',q);misses++}
for(const q of negatives)if(plan(q,[]).current.includes('Relevant principle:')){console.log('false match',q);misses++}
console.log(examples.length+negatives.length-misses,'of',examples.length+negatives.length,'development cases')
